import { beforeEach, describe, expect, it } from 'vitest'
import { createInitialDemoState, DEMO_ACCOUNTS } from './demoData'
import { demoReducer, getDepartmentQueue, getPublicQueueSnapshot, getQueueCounts } from './demoStore'
import { manilaDateString } from '../lib/businessDate'

const admin = DEMO_ACCOUNTS.find((item) => item.role === 'admin')
const patient = DEMO_ACCOUNTS.find((item) => item.role === 'patient')
const labStaff = DEMO_ACCOUNTS.find((item) => item.departmentId === 'lab')

describe('shared frontend demo workflows', () => {
  let state
  beforeEach(() => { state = createInitialDemoState() })

  it('seeds versioned fictional departments, services, and publication states', () => {
    expect(state.version).toBe(2)
    expect(state.departments).toHaveLength(9)
    expect(state.departments.every((item) => item.description.startsWith('TRAINING SAMPLE'))).toBe(true)
    expect(state.services.length).toBeGreaterThanOrEqual(22)
    expect(state.services.every((item) => item.description.startsWith('TRAINING SAMPLE'))).toBe(true)
    expect(state.schedules.some((item) => item.departmentId === 'lab' && item.date === manilaDateString() && item.time === '09:00' && item.capacity === 1)).toBe(true)
    expect(state.schedules.some((item) => !item.published)).toBe(true)
    expect(state.schedules.some((item) => !item.enabled)).toBe(true)
    expect(state.bookingPeriods.some((item) => !item.published && !item.open)).toBe(true)
  })

  it('keeps appointment approval separate from queue admission', () => {
    const pending = state.appointments.find((item) => item.status === 'Pending')
    state = demoReducer(state, { type: 'APPOINTMENT_STATUS', payload: { id: pending.id, status: 'Confirmed' }, actor: admin })
    expect(state.appointments.find((item) => item.id === pending.id).status).toBe('Confirmed')
    expect(state.queues.some((item) => item.appointmentId === pending.id)).toBe(false)
  })

  it('books an open published slot and reflects it in shared records', () => {
    const schedule = state.schedules.find((item) => item.departmentId === 'lab' && item.published && item.enabled && !state.appointments.some((a) => a.date === item.date && a.time === item.time && a.departmentId === item.departmentId))
    const result = demoReducer(state, { type: 'BOOK', actor: patient, payload: { departmentId: 'lab', serviceId: 'blood', date: schedule.date, scheduleId: schedule.id, purpose: 'Blood test' } })
    expect(result.appointments[0]).toMatchObject({ patientId: patient.id, departmentId: 'lab', serviceId: 'blood', status: 'Pending' })
    expect(result.queues).toHaveLength(state.queues.length)
    expect(result.notifications[0].patientId).toBe(patient.id)
  })

  it('protects demo schedule capacity when the last space is used', () => {
    const schedule = state.schedules.find((item) => item.departmentId === 'lab' && item.published && item.enabled && !state.appointments.some((a) => a.date === item.date && a.time === item.time && a.departmentId === item.departmentId))
    const limited = { ...state, schedules: state.schedules.map((item) => item.id === schedule.id ? { ...item, capacity: 1 } : item) }
    const request = { departmentId: 'lab', serviceId: 'blood', date: schedule.date, scheduleId: schedule.id, purpose: 'Blood test' }
    const first = demoReducer(limited, { type: 'BOOK', actor: patient, payload: request })
    expect(first.appointments).toHaveLength(limited.appointments.length + 1)
    expect(() => demoReducer(first, { type: 'BOOK', actor: patient, payload: request })).toThrow('no longer available')
  })

  it('rejects check-in before confirmation and duplicate check-in', () => {
    expect(() => demoReducer(state, { type: 'CHECK_IN', actor: labStaff, payload: { appointmentId: 'apt-1005', departmentId: 'lab' } })).toThrow('Only a confirmed appointment')
    const admitted = demoReducer(state, { type: 'CHECK_IN', actor: labStaff, payload: { appointmentId: 'apt-1008', departmentId: 'lab' } })
    expect(admitted.queues.filter((item) => item.appointmentId === 'apt-1008')).toHaveLength(1)
    expect(admitted.queues.at(-1).number).toMatch(/^LAB-\d{3}$/)
    expect(() => demoReducer(admitted, { type: 'CHECK_IN', actor: labStaff, payload: { appointmentId: 'apt-1008', departmentId: 'lab' } })).toThrow('already been checked in')
  })

  it('prevents staff from viewing or changing another department queue', () => {
    expect(() => demoReducer(state, { type: 'QUEUE_ACTION', actor: labStaff, payload: { departmentId: 'consult', action: 'CALL_NEXT' } })).toThrow('assigned to a different department')
  })

  it('calls next, completes service, updates appointment, and preserves department numbering', () => {
    state = demoReducer(state, { type: 'QUEUE_ACTION', actor: DEMO_ACCOUNTS.find((item) => item.departmentId === 'pharmacy'), payload: { departmentId: 'pharmacy', action: 'CALL_NEXT' } })
    const called = getDepartmentQueue(state, 'pharmacy').find((item) => item.status === 'Serving')
    expect(called.number).toBe('PHA-001')
    state = demoReducer(state, { type: 'QUEUE_ACTION', actor: DEMO_ACCOUNTS.find((item) => item.departmentId === 'pharmacy'), payload: { departmentId: 'pharmacy', queueId: called.id, status: 'Completed' } })
    expect(state.appointments.find((item) => item.id === called.appointmentId).status).toBe('Completed')
    expect(getQueueCounts(getDepartmentQueue(state, 'pharmacy')).Completed).toBe(1)
    expect(getDepartmentQueue(state, 'lab').some((item) => item.number === 'LAB-001')).toBe(true)
  })

  it('rejects booking into a closed month and preserves the seeded appointment', () => {
    const schedule = state.schedules.find((item) => item.departmentId === 'lab')
    const originalCount = state.appointments.length
    state = demoReducer(state, { type: 'SAVE_PERIOD', actor: admin, payload: { month: schedule.date.slice(0, 7), published: true, open: false } })
    expect(() => demoReducer(state, { type: 'BOOK', actor: patient, payload: { departmentId: 'lab', serviceId: 'blood', date: schedule.date, scheduleId: schedule.id, purpose: 'Blood test' } })).toThrow('no longer available')
    expect(state.appointments).toHaveLength(originalCount)
    expect(state.appointments.some((item) => item.id === 'apt-1001')).toBe(true)
  })

  it('supports skipping, requeueing, no-show, and action history', () => {
    const staff = DEMO_ACCOUNTS.find((item) => item.departmentId === 'consult')
    const skipped = state.queues.find((item) => item.status === 'Skipped' && item.departmentId === 'consult')
    state = demoReducer(state, { type: 'QUEUE_ACTION', actor: staff, payload: { departmentId: 'consult', queueId: skipped.id, status: 'Waiting' } })
    expect(state.queues.find((item) => item.id === skipped.id).status).toBe('Waiting')
    state = demoReducer(state, { type: 'QUEUE_ACTION', actor: staff, payload: { departmentId: 'consult', queueId: skipped.id, status: 'No-show' } })
    expect(state.queues.find((item) => item.id === skipped.id).history.at(-1).action).toBe('Marked no-show')
    expect(state.notifications.some((item) => item.patientId === skipped.patientId && item.title === 'Queue status updated')).toBe(true)
  })

  it('registers demo-only patient profiles and prevents duplicate emails', () => {
    const profile = { id: 'patient-new-test', name: 'Robin Sample', email: 'ROBIN@DEMO.QUEUEEASE', phone: '09170000000' }
    state = demoReducer(state, { type: 'REGISTER_PATIENT', payload: profile })
    expect(state.patients.at(-1)).toMatchObject({ id: profile.id, name: profile.name, email: profile.email.toLowerCase() })
    expect(() => demoReducer(state, { type: 'REGISTER_PATIENT', payload: { ...profile, id: 'patient-duplicate' } })).toThrow('already uses that email')
  })

  it('projects public queue data without patient identity fields', () => {
    const snapshot = getPublicQueueSnapshot(state)
    expect(snapshot).toHaveLength(9)
    expect(snapshot.find((item) => item.departmentId === 'lab')).toMatchObject({ servingNumber: 'LAB-001', nextNumbers: ['LAB-002'] })
    expect(JSON.stringify(snapshot)).not.toContain('Maya Santos')
    expect(snapshot[0]).not.toHaveProperty('patient')
    expect(snapshot[0]).not.toHaveProperty('patientId')
  })
})
