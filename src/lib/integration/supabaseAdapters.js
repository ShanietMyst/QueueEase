import { createAppointmentAvailabilityGateway } from '../appointmentAvailability'

/** Supabase transport adapters for the reviewed QueueEase RPC contract. */
export function createSupabaseAdapters(client) {
  if (!client?.rpc || !client?.auth) throw new TypeError('A configured Supabase client is required.')
  const rpc = async (name, args = {}) => {
    const { data, error } = Object.keys(args).length ? await client.rpc(name, args) : await client.rpc(name)
    if (error) throw error
    return data
  }
  const availability = createAppointmentAvailabilityGateway({
    async loadAvailability({ departmentId, serviceId, month }) {
      const date = `${month}-01`
      const [year, monthNumber] = month.split('-').map(Number)
      const endDate = `${year}-${String(monthNumber).padStart(2, '0')}-${new Date(Date.UTC(year, monthNumber, 0)).getUTCDate()}`
      const rows = await rpc('get_booking_calendar', {
        p_department_id: departmentId,
        p_service_id: serviceId,
        p_month: date,
      })
      return (rows || []).map((row) => ({
        scheduleId: row.schedule_id,
        departmentId,
        serviceId,
        date: row.service_date,
        timeSlot: row.time_slot,
        capacity: row.capacity,
        reservedCount: row.booked,
        remainingCapacity: row.remaining,
        isPublished: row.is_published,
        isEnabled: row.is_available,
        bookingPeriod: {
          isPublished: row.period_published,
          isOpen: row.is_open,
          startDate: date,
          endDate,
        },
      }))
    },
    async bookAppointment({ departmentId, serviceId, scheduleId, purpose, notes }) {
      return rpc('book_department_appointment', {
        p_department_id: departmentId,
        p_service_id: serviceId,
        p_schedule_id: scheduleId,
        p_purpose: purpose,
        p_notes: notes || '',
      })
    },
  })

  return Object.freeze({
    auth: Object.freeze({
      signIn: (credentials) => client.auth.signInWithPassword(credentials),
      register: ({ email, password, fullName, contactNumber }) => client.auth.signUp({
        email, password, options: { data: { full_name: fullName, contact_number: contactNumber } },
      }),
      signOut: () => client.auth.signOut(),
      session: () => client.auth.getSession(),
      async profile(userId) {
        const { data, error } = await client.from('users')
          .select('id,full_name,email,contact_number,role,is_active')
          .eq('id', userId).maybeSingle()
        if (error) throw error
        return data
      },
    }),
    availability,
    catalog: Object.freeze({ loadBookingCatalog: () => rpc('get_patient_booking_catalog') }),
    patient: Object.freeze({
      cancelAppointment: (appointmentId) => rpc('cancel_appointment', { p_appointment_id: appointmentId }),
      async appointments() {
        const value = await rpc('patient_appointment_history')
        return Array.isArray(value) ? value : typeof value === 'string' ? JSON.parse(value) : []
      },
      async queues() {
        const { data, error } = await client.from('queue_records')
          .select('id,appointment_id,queue_number,service_date,status,checked_in_at,created_at')
          .order('created_at', { ascending: false })
        if (error) throw error
        return data || []
      },
      async liveQueues() {
        const value = await rpc('patient_live_queue_snapshot')
        const rows = typeof value === 'string' ? JSON.parse(value) : value || []
        return (Array.isArray(rows) ? rows : []).map((row) => ({
          queue_id: row.queue_id,
          queue_number: row.queue_number,
          department_name: row.department_name,
          service_name: row.service_name,
          status: row.status,
          currently_serving: row.currently_serving ?? null,
          people_ahead: Number(row.people_ahead || 0),
          updated_at: row.updated_at,
        }))
      },
      async notifications() {
        const { data, error } = await client.from('notifications')
          .select('id,category,title,message,is_read,created_at')
          .eq('recipient_role', 'user').order('created_at', { ascending: false })
        if (error) throw error
        return data || []
      },
      async markNotificationRead(notificationId) {
        const { data, error } = await client.from('notifications').update({ is_read: true })
          .eq('id', notificationId).select('id').maybeSingle()
        if (error) throw error
        if (!data) throw new Error('Notification was not updated. Refresh and try again.')
        return data
      },
    }),
    administrator: Object.freeze({
      async portalSnapshot() {
        const value = await rpc('admin_portal_snapshot')
        return typeof value === 'string' ? JSON.parse(value) : value
      },
      async hospitalQueueSnapshot() {
        const value = await rpc('admin_hospital_queue_snapshot')
        const snapshot = typeof value === 'string' ? JSON.parse(value) : value || {}
        return {
          serviceDate: snapshot.service_date || null,
          queues: (Array.isArray(snapshot.queues) ? snapshot.queues : []).map((row) => ({
            queueId: row.queue_id,
            departmentId: row.department_id,
            departmentName: row.department_name,
            queueNumber: row.queue_number,
            patientName: row.patient_name,
            serviceId: row.service_id,
            serviceName: row.service_name,
            priority: row.priority,
            status: row.status,
            checkedInAt: row.checked_in_at,
          })),
        }
      },
      async settings() {
        const { data, error } = await client.from('system_settings')
          .select('setting_name,setting_value')
          .in('setting_name', ['queueease_checkin_enabled', 'queueease_priority_proof_policy'])
        if (error) throw error
        return data || []
      },
      async appointments() {
        const { data, error } = await client.from('appointments')
          .select('id,user_id,full_name,contact_number,email,purpose,notes,appointment_date,time_slot,status,created_at,schedule_id')
          .order('created_at', { ascending: false })
        if (error) throw error
        return data || []
      },
      decideAppointment: (appointmentId, status) => rpc('admin_decide_appointment', { p_appointment_id: appointmentId, p_status: status }),
      setCheckinEnabled: (enabled) => rpc('admin_set_checkin_enabled', { p_enabled: enabled }),
      verifyPatientPriority: (userId, departmentId, priority) => rpc('admin_verify_patient_priority', { p_user_id: userId, p_department_id: departmentId, p_priority: priority }),
      setPriorityProofPolicy: (policy) => rpc('admin_set_priority_proof_policy', { p_policy: policy }),
      publishAnnouncement: (title, message) => rpc('admin_publish_announcement', { p_title: title, p_message: message }),
      async activityLogs() {
        const { data, error } = await client.from('activity_logs')
          .select('id,actor_type,actor_id,action,entity_type,entity_id,details,created_at')
          .order('created_at', { ascending: false }).limit(100)
        if (error) throw error
        return data || []
      },
      async updateProfile(userId, profile) {
        const { data, error } = await client.from('users')
          .update({ full_name: profile.fullName, contact_number: profile.contactNumber })
          .eq('id', userId).select('id,full_name,contact_number').maybeSingle()
        if (error) throw error
        if (!data) throw new Error('Profile was not updated. Refresh and try again.')
        return data
      },
      updatePassword: (password) => client.auth.updateUser({ password }),
      upsertDepartment: (value) => rpc('admin_upsert_department_details', { p_id: value.id ?? null, p_code: value.code, p_name: value.name, p_prefix: value.prefix, p_active: value.active, p_description: value.description || '' }),
      upsertService: (value) => rpc('admin_upsert_service_details', { p_id: value.id ?? null, p_department_id: value.departmentId, p_code: value.code, p_name: value.name, p_active: value.active, p_bookable: value.bookable, p_description: value.description || '' }),
      saveSchedule: (value) => rpc('admin_upsert_department_schedule', { p_schedule_id: value.id ?? null, p_department_id: value.departmentId, p_service_id: value.serviceId, p_service_date: value.date, p_time_slot: value.timeSlot, p_capacity: value.capacity, p_is_available: value.enabled }),
      publishSchedule: (scheduleId, published) => rpc('admin_set_schedule_published', { p_schedule_id: scheduleId, p_is_published: published }),
      setBookingPeriod: (month, published, open) => rpc('admin_set_booking_period', { p_period_month: `${month}-01`, p_is_published: published, p_is_open: open }),
      setStaffAccountActive: (userId, active) => rpc('admin_set_staff_account_active', { p_user_id: userId, p_active: active }),
      stageStaffInvitation: (value) => rpc('admin_stage_staff_invitation', {
        p_full_name: value.fullName,
        p_email: value.email,
        p_contact_number: value.contactNumber,
        p_department_id: Number(value.departmentId),
        p_can_check_in: Boolean(value.canCheckIn),
        p_can_verify_priority: Boolean(value.canVerifyPriority),
        p_can_manage_queue: Boolean(value.canManageQueue),
      }),
      cancelStaffInvitation: (invitationId) => rpc('admin_cancel_staff_invitation', { p_invitation_id: invitationId }),
      async staffAccounts() {
        const value = await rpc('admin_staff_accounts')
        return Array.isArray(value) ? value : typeof value === 'string' ? JSON.parse(value) : []
      },
      async inviteStaff(details) {
        const { data, error } = await client.functions.invoke('admin-invite-staff', { body: details })
        if (error) throw new Error(data?.error || 'The staff invitation could not be completed. Check Staff Management for its current status.')
        if (data?.status === 'sending' && data.activated === false) return data
        if (!data?.invited) throw new Error(data?.error || 'The staff invitation was not completed.')
        if (data.activated !== true && !['pending', 'invited'].includes(data.status)) {
          throw new Error(data.error || 'The invitation status could not be verified. Check Staff Management before retrying.')
        }
        return data
      },
      assignStaff: (assignment) => rpc('admin_assign_department_staff', { p_user_id: assignment.userId, p_department_id: assignment.departmentId, p_can_check_in: assignment.canCheckIn, p_can_verify_priority: assignment.canVerifyPriority, p_can_manage_queue: assignment.canManageQueue, p_active: assignment.active }),
    }),
    staff: Object.freeze({
      async portalSnapshot() {
        const value = await rpc('staff_portal_snapshot')
        return typeof value === 'string' ? JSON.parse(value) : value
      },
      checkInAppointment: (appointmentId) => rpc('staff_check_in_appointment', { p_appointment_id: appointmentId }),
      callNext: (departmentId) => rpc('staff_advance_department_queue', { p_department_id: departmentId }),
      updateQueueStatus: (queueId, status) => rpc('staff_set_department_queue_status', { p_queue_id: queueId, p_status: status }),
      registerWalkin: (walkin) => rpc('staff_register_walkin', {
        p_service_id: walkin.serviceId,
        p_full_name: walkin.fullName,
        p_contact_number: walkin.contactNumber || '',
        p_email: walkin.email || '',
        p_requested_priority_type: walkin.requestedPriorityType || 'Regular',
        p_request_id: walkin.requestId,
      }),
    }),
    publicDisplay: Object.freeze({
      async snapshot() {
        const rows = await rpc('public_department_queue_snapshot')
        return (Array.isArray(rows) ? rows : []).map((entry) => {
          const row = typeof entry === 'string' ? JSON.parse(entry) : entry
          return Object.freeze({
            departmentId: row.department_id,
            departmentName: row.department_name,
            currentlyServing: typeof row.currently_serving === 'string' ? row.currently_serving : null,
            waitingNumbers: Array.isArray(row.waiting) ? row.waiting.filter((number) => typeof number === 'string') : [],
            services: (Array.isArray(row.services) ? row.services : []).map((service) => ({
              serviceId: service.service_id,
              serviceName: service.service_name,
              currentlyServing: typeof service.currently_serving === 'string' ? service.currently_serving : null,
              waitingNumbers: Array.isArray(service.waiting) ? service.waiting.filter((number) => typeof number === 'string') : [],
            })),
          })
        })
      },
    }),
  })
}
