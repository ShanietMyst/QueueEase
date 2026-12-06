import { describe, expect, it, vi } from 'vitest'
import { classifyAppointmentDate } from '../appointmentAvailability'
import { createSupabaseAdapters } from './supabaseAdapters'

function fakeClient(reply = { data: [], error: null }, tableReply = { data: [], error: null }) {
  const query = {
    select: vi.fn(() => query), eq: vi.fn(() => query), in: vi.fn(() => query), order: vi.fn(() => query),
    update: vi.fn(() => query), limit: vi.fn(() => query), maybeSingle: vi.fn(async () => tableReply),
    single: vi.fn(async () => tableReply), then: (resolve, reject) => Promise.resolve(tableReply).then(resolve, reject),
  }
  return {
    rpc: vi.fn(async () => reply),
    from: vi.fn(() => query),
    query,
    auth: {
      signInWithPassword: vi.fn(), signUp: vi.fn(), signOut: vi.fn(), getSession: vi.fn(), updateUser: vi.fn(),
    },
    functions: { invoke: vi.fn(async () => ({ data: { invited: true, activated: true, status: 'activated' }, error: null })) },
  }
}

describe('Supabase adapter boundary', () => {
  it('loads the production patient catalog through its existing RPC', async () => {
    const catalog = { departments: [{ id: 4, name: 'Dental' }], services: [{ id: 8, department_id: 4, name: 'Consultation' }] }
    const client = fakeClient({ data: catalog, error: null })
    const adapter = createSupabaseAdapters(client)

    await expect(adapter.catalog.loadBookingCatalog()).resolves.toEqual(catalog)
    expect(client.rpc).toHaveBeenCalledWith('get_patient_booking_catalog')
  })

  it('maps only the published calendar response to frontend availability', async () => {
    const client = fakeClient({ data: [{ schedule_id: 12, service_date: '2027-02-03', time_slot: '09:00', capacity: 3, booked: 2, remaining: 1, is_available: true, is_published: true, period_published: true, is_open: true }], error: null })
    const adapter = createSupabaseAdapters(client)
    const rows = await adapter.availability.loadAvailability({ departmentId: 4, serviceId: 8, month: '2027-02' })
    expect(client.rpc).toHaveBeenCalledWith('get_booking_calendar', { p_department_id: 4, p_service_id: 8, p_month: '2027-02-01' })
    expect(rows[0]).toMatchObject({ scheduleId: 12, departmentId: 4, serviceId: 8, reservedCount: 2, remainingCapacity: 1, isPublished: true, bookingPeriod: { isPublished: true, isOpen: true } })
  })

  it('preserves date-level unpublished state without inventing a slot', async () => {
    const client = fakeClient({ data: [{ schedule_id: null, service_date: '2027-02-03', time_slot: null, capacity: null, booked: null, remaining: null, is_available: null, is_published: false, period_published: true, is_open: true }], error: null })
    const adapter = createSupabaseAdapters(client)
    const rows = await adapter.availability.loadAvailability({ departmentId: 4, serviceId: 8, month: '2027-02' })
    expect(rows[0]).toMatchObject({ scheduleId: null, isPublished: false, isEnabled: null, capacity: null, bookingPeriod: { isPublished: true, isOpen: true } })
  })

  it('maps backend state to available, full, disabled, and unpublished calendar states', async () => {
    const base = { capacity: 2, booked: 0, remaining: 2, is_available: true, is_published: true, period_published: true, is_open: true }
    const rows = [
      { ...base, schedule_id: 1, service_date: '2027-02-02', time_slot: '09:00', booked: 1, remaining: 1 },
      { ...base, schedule_id: 2, service_date: '2027-02-03', time_slot: '09:00', booked: 2, remaining: 0 },
      { ...base, schedule_id: 3, service_date: '2027-02-04', time_slot: '09:00', is_available: false },
      { ...base, schedule_id: null, service_date: '2027-02-05', time_slot: null, capacity: null, booked: null, remaining: null, is_available: null, is_published: false },
    ]
    const adapter = createSupabaseAdapters(fakeClient({ data: rows, error: null }))
    const schedules = await adapter.availability.loadAvailability({ departmentId: 4, serviceId: 8, month: '2027-02' })
    const state = (date) => classifyAppointmentDate({ date, schedules, today: '2027-01-01' })
    expect(state('2027-02-02')).toMatchObject({ status: 'available', reason: 'remaining_capacity' })
    expect(state('2027-02-03')).toMatchObject({ status: 'full', reason: 'capacity_full' })
    expect(state('2027-02-04')).toMatchObject({ status: 'full', reason: 'administrator_disabled' })
    expect(state('2027-02-05')).toMatchObject({ status: 'unavailable', reason: 'schedule_unpublished' })
  })

  it('does not turn a backend error into demo data', async () => {
    const failure = new Error('permission denied')
    const adapter = createSupabaseAdapters(fakeClient({ data: null, error: failure }))
    await expect(adapter.availability.loadAvailability({ departmentId: 1, serviceId: 2, month: '2027-02' })).rejects.toBe(failure)
  })

  it('sends booking through the department-aware transaction endpoint', async () => {
    const client = fakeClient({ data: 42, error: null })
    const adapter = createSupabaseAdapters(client)
    await adapter.availability.bookAppointment({ departmentId: 4, serviceId: 8, scheduleId: 12, date: '2027-02-03', timeSlot: '09:00', purpose: 'Review', notes: '' })
    expect(client.rpc).toHaveBeenCalledWith('book_department_appointment', { p_department_id: 4, p_service_id: 8, p_schedule_id: 12, p_purpose: 'Review', p_notes: '' })
  })

  it('uses the auth signup metadata consumed by the profile trigger', async () => {
    const client = fakeClient()
    const adapter = createSupabaseAdapters(client)
    await adapter.auth.register({ email: 'patient@example.test', password: 'not-a-real-password', fullName: 'Test Patient', contactNumber: '09170000000' })
    expect(client.auth.signUp).toHaveBeenCalledWith({
      email: 'patient@example.test', password: 'not-a-real-password',
      options: { data: { full_name: 'Test Patient', contact_number: '09170000000' } },
    })
  })

  it('loads patient history through its identity-scoped RPC and queue/notification tables', async () => {
    const client = fakeClient({ data: [], error: null }, { data: [{ id: 7 }], error: null })
    const adapter = createSupabaseAdapters(client)
    await adapter.patient.appointments()
    expect(client.rpc).toHaveBeenNthCalledWith(1, 'patient_appointment_history')
    await adapter.patient.queues()
    expect(client.from).toHaveBeenNthCalledWith(1, 'queue_records')
    expect(client.query.select).toHaveBeenNthCalledWith(1, 'id,appointment_id,queue_number,service_date,status,checked_in_at,created_at')
    await adapter.patient.notifications()
    expect(client.from).toHaveBeenNthCalledWith(2, 'notifications')
    expect(client.query.eq).toHaveBeenCalledWith('recipient_role', 'user')
  })

  it('loads administrator appointment review rows with the existing RLS-protected read', async () => {
    const client = fakeClient({ data: [], error: null }, { data: [{ id: 4, status: 'Pending' }], error: null })
    const adapter = createSupabaseAdapters(client)
    await expect(adapter.administrator.appointments()).resolves.toEqual([{ id: 4, status: 'Pending' }])
    expect(client.from).toHaveBeenCalledWith('appointments')
  })

  it('fails on patient history RPC errors instead of returning demo records', async () => {
    const denied = new Error('permission denied')
    const client = fakeClient({ data: null, error: denied }, { data: null, error: denied })
    const adapter = createSupabaseAdapters(client)
    await expect(adapter.patient.appointments()).rejects.toBe(denied)
  })

  it('returns only the identity-scoped patient history projection from Supabase', async () => {
    const history = [{ id: 3, department_name: 'Authorized Department', service_name: 'Authorized Service', status: 'Confirmed' }]
    const client = fakeClient({ data: history, error: null })
    const adapter = createSupabaseAdapters(client)
    await expect(adapter.patient.appointments()).resolves.toEqual(history)
    expect(client.rpc).toHaveBeenCalledWith('patient_appointment_history')
    expect(JSON.stringify(history)).not.toContain('user_id')
  })

  it('keeps public queue projections on a strict privacy allowlist', async () => {
    const client = fakeClient({ data: [{
      department_id: 9, department_name: 'Authorized Fixture Dept', currently_serving: 'FX-002',
      waiting: ['FX-003'], patient_name: 'Must never reach UI', email: 'private@example.test',
    }], error: null })
    const snapshot = await createSupabaseAdapters(client).publicDisplay.snapshot()
    expect(snapshot).toEqual([{ departmentId: 9, departmentName: 'Authorized Fixture Dept', currentlyServing: 'FX-002', waitingNumbers: ['FX-003'], services: [] }])
    expect(JSON.stringify(snapshot)).not.toContain('private@example.test')
    expect(JSON.stringify(snapshot)).not.toContain('Must never reach UI')
    expect(client.rpc).toHaveBeenCalledWith('public_department_queue_snapshot')
  })

  it('loads an empty public queue result as an empty department list', async () => {
    const client = fakeClient({ data: [], error: null })
    await expect(createSupabaseAdapters(client).publicDisplay.snapshot()).resolves.toEqual([])
    expect(client.rpc).toHaveBeenCalledWith('public_department_queue_snapshot')
  })

  it('propagates public queue RPC failures to the UI error state', async () => {
    const failure = new Error('function not found in schema cache')
    const client = fakeClient({ data: null, error: failure })
    await expect(createSupabaseAdapters(client).publicDisplay.snapshot()).rejects.toBe(failure)
  })

  it('loads department queues from the authorized admin portal snapshot', async () => {
    const snapshot = { queues: [{ department_id: 3, department_name: 'Imaging', currently_serving: null, waiting: [] }] }
    const client = fakeClient({ data: snapshot, error: null })
    await expect(createSupabaseAdapters(client).administrator.portalSnapshot()).resolves.toEqual(snapshot)
    expect(client.rpc).toHaveBeenCalledWith('admin_portal_snapshot')
  })

  it('loads identity-bearing hospital queue rows only through the admin snapshot RPC', async () => {
    const client = fakeClient({ data: {
      service_date: '2026-12-04',
      queues: [{
        queue_id: 22, department_id: 3, department_name: 'Imaging', queue_number: 'IMG-004',
        patient_name: 'Queue Fixture', service_id: 8, service_name: 'X-ray', priority: 'PWD',
        status: 'Waiting', checked_in_at: '2026-12-04T02:30:00Z', patient_email: 'private@example.test',
      }],
    }, error: null })
    const snapshot = await createSupabaseAdapters(client).administrator.hospitalQueueSnapshot()
    expect(client.rpc).toHaveBeenCalledWith('admin_hospital_queue_snapshot')
    expect(snapshot).toEqual({
      serviceDate: '2026-12-04',
      queues: [{
        queueId: 22, departmentId: 3, departmentName: 'Imaging', queueNumber: 'IMG-004',
        patientName: 'Queue Fixture', serviceId: 8, serviceName: 'X-ray', priority: 'PWD',
        status: 'Waiting', checkedInAt: '2026-12-04T02:30:00Z',
      }],
    })
    expect(JSON.stringify(snapshot)).not.toContain('private@example.test')
  })

  it('loads administrator activity from the RLS-protected activity log table', async () => {
    const events = [{ id: 2, action: 'appointment_confirmed' }]
    const client = fakeClient({ data: [], error: null }, { data: events, error: null })
    await expect(createSupabaseAdapters(client).administrator.activityLogs()).resolves.toEqual(events)
    expect(client.from).toHaveBeenCalledWith('activity_logs')
    expect(client.query.select).toHaveBeenCalledWith('id,actor_type,actor_id,action,entity_type,entity_id,details,created_at')
    expect(client.query.limit).toHaveBeenCalledWith(100)
  })

  it('loads the signed-in patient queue snapshot through its identity-derived RPC', async () => {
    const client = fakeClient({ data: [{ queue_id: 12, queue_number: 'LAB-008', department_name: 'Laboratory', service_name: 'CBC', status: 'Waiting', currently_serving: 'LAB-005', people_ahead: '2', updated_at: '2026-12-03T10:00:00Z', patient_name: 'must not be returned' }], error: null })
    const result = await createSupabaseAdapters(client).patient.liveQueues()
    expect(client.rpc).toHaveBeenCalledWith('patient_live_queue_snapshot')
    expect(result).toEqual([{ queue_id: 12, queue_number: 'LAB-008', department_name: 'Laboratory', service_name: 'CBC', status: 'Waiting', currently_serving: 'LAB-005', people_ahead: 2, updated_at: '2026-12-03T10:00:00Z' }])
    expect(result[0]).not.toHaveProperty('patient_name')
  })

  it('routes administrator decision, explicit check-in setting, and staff queue actions to their authorized RPCs', async () => {
    const client = fakeClient({ data: null, error: null })
    const adapter = createSupabaseAdapters(client)
    await adapter.administrator.decideAppointment(15, 'Confirmed')
    await adapter.administrator.setCheckinEnabled(true)
    await adapter.staff.checkInAppointment(15)
    await adapter.staff.callNext(9)
    await adapter.staff.updateQueueStatus(33, 'Completed')
    await adapter.staff.registerWalkin({ serviceId: 8, fullName: 'Walk-in Fixture' })
    expect(client.rpc.mock.calls).toEqual([
      ['admin_decide_appointment', { p_appointment_id: 15, p_status: 'Confirmed' }],
      ['admin_set_checkin_enabled', { p_enabled: true }],
      ['staff_check_in_appointment', { p_appointment_id: 15 }],
      ['staff_advance_department_queue', { p_department_id: 9 }],
      ['staff_set_department_queue_status', { p_queue_id: 33, p_status: 'Completed' }],
      ['staff_register_walkin', { p_service_id: 8, p_full_name: 'Walk-in Fixture', p_contact_number: '', p_email: '' }],
    ])
    expect(JSON.stringify(client.rpc.mock.calls)).not.toContain('patient_user_id')
  })

  it('routes announcement publishing and management mutations to existing RPC contracts', async () => {
    const client = fakeClient({ data: null, error: null })
    const adapter = createSupabaseAdapters(client)
    await adapter.administrator.publishAnnouncement('Service update', 'Clinic opens at 9.')
    await adapter.administrator.decideAppointment(21, 'Rejected')
    await adapter.administrator.saveSchedule({ id: 2, departmentId: 3, serviceId: 4, date: '2027-01-08', timeSlot: '09:00', capacity: 12, enabled: true })
    await adapter.administrator.publishSchedule(2, true)
    await adapter.administrator.setBookingPeriod('2027-01', true, false)
    await adapter.administrator.assignStaff({ userId: '00000000-0000-4000-8000-000000000008', departmentId: 3, canCheckIn: true, canVerifyPriority: false, canManageQueue: true, active: true })
    expect(client.rpc.mock.calls).toEqual([
      ['admin_publish_announcement', { p_title: 'Service update', p_message: 'Clinic opens at 9.' }],
      ['admin_decide_appointment', { p_appointment_id: 21, p_status: 'Rejected' }],
      ['admin_upsert_department_schedule', { p_schedule_id: 2, p_department_id: 3, p_service_id: 4, p_service_date: '2027-01-08', p_time_slot: '09:00', p_capacity: 12, p_is_available: true }],
      ['admin_set_schedule_published', { p_schedule_id: 2, p_is_published: true }],
      ['admin_set_booking_period', { p_period_month: '2027-01-01', p_is_published: true, p_is_open: false }],
      ['admin_assign_department_staff', { p_user_id: '00000000-0000-4000-8000-000000000008', p_department_id: 3, p_can_check_in: true, p_can_verify_priority: false, p_can_manage_queue: true, p_active: true }],
    ])
  })

  it('routes staff invitation and account activation through the protected admin transports', async () => {
    const client = fakeClient({ data: [{ id: 'staff-id', role: 'staff', is_active: false }], error: null })
    const adapter = createSupabaseAdapters(client)
    const accounts = await adapter.administrator.staffAccounts()
    await adapter.administrator.setStaffAccountActive('staff-id', true)
    await adapter.administrator.stageStaffInvitation({ fullName: 'Clinic Staff', email: 'staff@example.invalid', contactNumber: '+639171234567', departmentId: 4, canCheckIn: true, canVerifyPriority: false, canManageQueue: true })
    await adapter.administrator.inviteStaff({ invitationId: 'new-invitation-id' })
    expect(accounts).toEqual([{ id: 'staff-id', role: 'staff', is_active: false }])
    expect(client.rpc.mock.calls).toEqual([
      ['admin_staff_accounts'],
      ['admin_set_staff_account_active', { p_user_id: 'staff-id', p_active: true }],
      ['admin_stage_staff_invitation', { p_full_name: 'Clinic Staff', p_email: 'staff@example.invalid', p_contact_number: '+639171234567', p_department_id: 4, p_can_check_in: true, p_can_verify_priority: false, p_can_manage_queue: true }],
    ])
    expect(client.functions.invoke).toHaveBeenCalledWith('admin-invite-staff', {
      body: { invitationId: 'new-invitation-id' },
    })
    expect(adapter.administrator.setStaffRole).toBeUndefined()
    expect(JSON.stringify(client.rpc.mock.calls)).not.toContain('patient_user_id')
  })

  it('returns an honest pending status when an invitation is sent but activation needs retry', async () => {
    const client = fakeClient()
    client.functions.invoke.mockResolvedValue({ data: { invited: true, activated: false, status: 'invited', error: 'Retry activation.' }, error: null })
    const adapter = createSupabaseAdapters(client)
    await expect(adapter.administrator.inviteStaff({ invitationId: 'invitation-1' })).resolves.toMatchObject({ invited: true, activated: false, status: 'invited' })
  })

  it('surfaces an active invitation claim as retryable processing status', async () => {
    const client = fakeClient()
    client.functions.invoke.mockResolvedValue({ data: { invited: false, activated: false, status: 'sending', error: 'Another send attempt is already in progress.' }, error: null })
    const adapter = createSupabaseAdapters(client)
    await expect(adapter.administrator.inviteStaff({ invitationId: 'invitation-1' })).resolves.toMatchObject({ invited: false, activated: false, status: 'sending' })
  })

  it('maps only public department and service queue numbers from the no-argument snapshot', async () => {
    const client = fakeClient({ data: [{ department_id: 4, department_name: 'Laboratory', currently_serving: 'LAB-005', waiting: ['LAB-006'], services: [{ service_id: 8, service_name: 'CBC', currently_serving: 'LAB-005', waiting: ['LAB-006'], patient_name: 'private' }], patient_name: 'private' }], error: null })
    const adapter = createSupabaseAdapters(client)
    const result = await adapter.publicDisplay.snapshot()
    expect(client.rpc).toHaveBeenCalledWith('public_department_queue_snapshot')
    expect(result).toEqual([{ departmentId: 4, departmentName: 'Laboratory', currentlyServing: 'LAB-005', waitingNumbers: ['LAB-006'], services: [{ serviceId: 8, serviceName: 'CBC', currentlyServing: 'LAB-005', waitingNumbers: ['LAB-006'] }] }])
    expect(JSON.stringify(result)).not.toContain('private')
  })
})
