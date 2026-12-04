import { useEffect, useRef, useState } from 'react'
import { manilaDateString } from '../lib/businessDate'
import { createInitialDemoState, DEMO_STORAGE_KEY } from './demoData'

export function readDemoState() {
  try {
    const saved = localStorage.getItem(DEMO_STORAGE_KEY)
    if (saved) {
      const parsed = JSON.parse(saved)
      if (parsed?.version === 2 && parsed.seedDate === manilaDateString() && Array.isArray(parsed.departments) && Array.isArray(parsed.queues)) return parsed
    }
  } catch {
    // A corrupt or unavailable browser storage entry falls back to fresh demo data.
  }
  return createInitialDemoState()
}

function logAction(state, actor, action, departmentId) {
  return [{ id: `act-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`, actor: actor?.name || 'Demo user', action, departmentId, at: new Date().toISOString() }, ...state.activity]
}

function notifyPatient(state, patientId, title, message) {
  if (!patientId) return state.notifications
  return [{ id: `note-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`, patientId, title, message, at: new Date().toISOString(), read: false }, ...state.notifications]
}

function ensureAdmin(actor) {
  if (actor?.role !== 'admin') throw new Error('Choose the administrator demo account for this action.')
}

function ensureStaffDepartment(actor, departmentId) {
  if (!['admin', 'staff'].includes(actor?.role)) throw new Error('A staff or administrator demo account is required.')
  if (actor.role === 'staff' && actor.departmentId !== departmentId) throw new Error('This staff demo account is assigned to a different department.')
}

export function demoReducer(state, { type, payload = {}, actor }) {
  if (type === 'RESET') return createInitialDemoState()
  if (type === 'REGISTER_PATIENT') {
    const name = payload.name?.trim()
    const email = payload.email?.trim().toLowerCase()
    if (!name || name.length < 2 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email || '')) throw new Error('Enter a name and valid email address.')
    if (state.patients.some((item) => item.email.toLowerCase() === email)) throw new Error('A demo patient profile already uses that email.')
    return { ...state, patients: [...state.patients, { id: payload.id, name, email, phone: payload.phone?.trim() || '' }], activity: logAction(state, { name }, 'Created a demo patient profile') }
  }
  if (type === 'BOOK') {
    if (actor?.role !== 'patient') throw new Error('Sign in to the patient demo account to book.')
    const schedule = state.schedules.find((item) => item.id === payload.scheduleId)
    const service = state.services.find((item) => item.id === payload.serviceId)
    const period = state.bookingPeriods.find((item) => item.month === payload.date?.slice(0, 7))
    const used = state.appointments.filter((item) => item.date === payload.date && item.time === schedule?.time && item.departmentId === schedule?.departmentId && ['Pending', 'Confirmed', 'Completed'].includes(item.status)).length
    if (!schedule || !service?.active || !service.bookable || !state.departments.some((item) => item.id === payload.departmentId && item.active) || schedule.date < manilaDateString() || !period?.published || !period?.open || !schedule.published || !schedule.enabled || used >= schedule.capacity) throw new Error('That appointment slot is no longer available. Choose another time.')
    if (service.departmentId !== schedule.departmentId || schedule.departmentId !== payload.departmentId) throw new Error('Choose a service and schedule from the same department.')
    const appointment = { id: `apt-${state.sequence.appointment}`, patientId: actor.id, patient: actor.name, email: actor.email, departmentId: payload.departmentId, serviceId: service.id, date: schedule.date, time: schedule.time, purpose: payload.purpose.trim(), status: 'Pending', createdAt: new Date().toISOString() }
    return { ...state, appointments: [appointment, ...state.appointments], sequence: { ...state.sequence, appointment: state.sequence.appointment + 1 }, notifications: notifyPatient(state, actor.id, 'Request received', `Your ${service.name} request is awaiting review.`), activity: logAction(state, actor, `Requested ${service.name}`, payload.departmentId) }
  }
  if (type === 'APPOINTMENT_STATUS') {
    ensureAdmin(actor)
    const appointment = state.appointments.find((item) => item.id === payload.id)
    if (!appointment || appointment.status !== 'Pending' || !['Confirmed', 'Rejected'].includes(payload.status)) throw new Error('Only pending appointments can be confirmed or rejected.')
    const appointments = state.appointments.map((item) => item.id === payload.id ? { ...item, status: payload.status } : item)
    const notifications = notifyPatient(state, appointment.patientId, `Appointment ${payload.status.toLowerCase()}`, `Your ${appointment.purpose} request for ${appointment.date} was ${payload.status.toLowerCase()}.`)
    return { ...state, appointments, notifications, activity: logAction(state, actor, `${payload.status} appointment ${appointment.id}`, appointment.departmentId) }
  }
  if (type === 'CANCEL_APPOINTMENT') {
    const appointment = state.appointments.find((item) => item.id === payload.id)
    if (!appointment || appointment.patientId !== actor?.id || !['Pending', 'Confirmed'].includes(appointment.status)) throw new Error('This appointment cannot be cancelled.')
    if (state.queues.some((item) => item.appointmentId === appointment.id)) throw new Error('An appointment cannot be cancelled after check-in. Please contact department staff.')
    return { ...state, appointments: state.appointments.map((item) => item.id === payload.id ? { ...item, status: 'Cancelled' } : item), notifications: notifyPatient(state, appointment.patientId, 'Appointment cancelled', `Your ${appointment.purpose} appointment for ${appointment.date} has been cancelled.`), activity: logAction(state, actor, `Cancelled appointment ${appointment.id}`, appointment.departmentId) }
  }
  if (type === 'CHECK_IN') {
    ensureStaffDepartment(actor, payload.departmentId)
    const appointment = state.appointments.find((item) => item.id === payload.appointmentId)
    if (!appointment || appointment.status !== 'Confirmed' || appointment.departmentId !== payload.departmentId || appointment.date !== manilaDateString()) throw new Error('Only a confirmed appointment scheduled for today in this department can be checked in.')
    if (state.queues.some((item) => item.appointmentId === appointment.id)) throw new Error('This appointment has already been checked in.')
    const department = state.departments.find((item) => item.id === appointment.departmentId)
    const order = Math.max(0, ...state.queues.filter((item) => item.departmentId === department.id && item.createdAt && manilaDateString(new Date(item.createdAt)) === manilaDateString()).map((item) => item.order)) + 1
    const queue = { id: `q-${department.id}-${Date.now()}`, appointmentId: appointment.id, patientId: appointment.patientId, patient: appointment.patient, departmentId: department.id, number: `${department.prefix}-${String(order).padStart(3, '0')}`, order, status: 'Waiting', createdAt: new Date().toISOString(), history: [{ action: 'Checked in', at: new Date().toISOString() }] }
    return { ...state, queues: [...state.queues, queue], notifications: notifyPatient(state, appointment.patientId, 'Checked in', `You have been checked in. Your queue number is ${queue.number}.`), activity: logAction(state, actor, `Checked in ${queue.number}`, department.id) }
  }
  if (type === 'QUEUE_ACTION') {
    ensureStaffDepartment(actor, payload.departmentId)
    const departmentQueues = state.queues.filter((item) => item.departmentId === payload.departmentId)
    const current = departmentQueues.find((item) => item.status === 'Serving')
    let target = payload.queueId ? state.queues.find((item) => item.id === payload.queueId) : null
    let nextStatus = payload.status
    if (payload.action === 'CALL_NEXT') {
      if (current) throw new Error(`${current.number} is still being served. Complete, skip, or recall that patient first.`)
      target = departmentQueues.filter((item) => item.status === 'Waiting').sort((a, b) => a.order - b.order)[0]
      nextStatus = 'Serving'
      if (!target) throw new Error('There are no waiting patients to call.')
    }
    if (payload.action === 'RECALL') {
      target = current
      nextStatus = 'Serving'
      if (!target) throw new Error('There is no currently serving patient to recall.')
    }
    if (!target || target.departmentId !== payload.departmentId) throw new Error('Queue record not found in this department.')
    const allowed = { Serving: ['Waiting', 'Skipped', 'Completed', 'No-show'], Waiting: ['Skipped', 'No-show'], Skipped: ['Waiting', 'No-show'] }
    if (payload.action !== 'RECALL' && payload.action !== 'CALL_NEXT' && !allowed[target.status]?.includes(nextStatus)) throw new Error(`Cannot change ${target.status} to ${nextStatus}.`)
    const actionLabel = payload.action === 'CALL_NEXT' ? 'Called' : payload.action === 'RECALL' ? 'Recalled' : nextStatus === 'Skipped' ? 'Skipped' : nextStatus === 'Completed' ? 'Completed' : nextStatus === 'No-show' ? 'Marked no-show' : 'Returned to waiting'
    const updated = { ...target, status: nextStatus, calledAt: nextStatus === 'Serving' ? new Date().toISOString() : target.calledAt, history: [...(target.history || []), { action: actionLabel, at: new Date().toISOString() }] }
    const queues = state.queues.map((item) => item.id === target.id ? updated : item)
    const appointments = nextStatus === 'Completed' && target.appointmentId
      ? state.appointments.map((item) => item.id === target.appointmentId ? { ...item, status: 'Completed' } : item)
      : state.appointments
    let notifications = state.notifications
    if (nextStatus === 'Serving') notifications = notifyPatient(state, target.patientId, payload.action === 'RECALL' ? 'Queue recalled' : 'Your turn is next', `Please proceed. Your number ${target.number} is being called.`)
    if (nextStatus === 'Completed') notifications = notifyPatient(state, target.patientId, 'Service completed', `Your service is complete. Thank you for visiting ${state.departments.find((item) => item.id === target.departmentId)?.name || 'the hospital'}.`)
    if (nextStatus === 'No-show') notifications = notifyPatient(state, target.patientId, 'Queue status updated', `Your number ${target.number} was marked no-show. Please speak with department staff if you need assistance.`)
    return { ...state, queues, appointments, notifications, activity: logAction(state, actor, `${actionLabel} ${target.number}`, target.departmentId) }
  }
  if (type === 'MARK_READ') {
    if (actor?.role !== 'patient') throw new Error('Patient demo access is required to update notifications.')
    return { ...state, notifications: state.notifications.map((item) => item.patientId === actor.id && (item.id === payload.id || payload.id === 'all') ? { ...item, read: true } : item) }
  }
  if (type === 'PROFILE') {
    if (actor?.role !== 'patient') throw new Error('Patient demo profile only.')
    return { ...state, patients: state.patients.map((item) => item.id === actor.id ? { ...item, name: payload.name.trim(), phone: payload.phone.trim() } : item) }
  }
  if (type === 'SAVE_DEPARTMENT') {
    ensureAdmin(actor)
    if (!payload.name.trim() || !/^[A-Z]{2,5}$/.test(payload.prefix.trim().toUpperCase())) throw new Error('Enter a department name and a 2-5 letter queue prefix.')
    const department = { id: payload.id || `department-${Date.now()}`, name: payload.name.trim(), prefix: payload.prefix.trim().toUpperCase(), color: payload.color || 'blue', active: payload.active ?? true, description: payload.description?.trim() || '' }
    const exists = state.departments.some((item) => item.prefix === department.prefix && item.id !== department.id)
    if (exists) throw new Error('That queue prefix is already in use.')
    if (state.departments.some((item) => item.name.toLowerCase() === department.name.toLowerCase() && item.id !== department.id)) throw new Error('A department with that name already exists.')
    const departments = payload.id ? state.departments.map((item) => item.id === payload.id ? department : item) : [...state.departments, department]
    return { ...state, departments, activity: logAction(state, actor, `${payload.id ? 'Updated' : 'Added'} department ${department.name}`) }
  }
  if (type === 'TOGGLE_DEPARTMENT') {
    ensureAdmin(actor)
    return { ...state, departments: state.departments.map((item) => item.id === payload.id ? { ...item, active: !item.active } : item), activity: logAction(state, actor, 'Changed department availability', payload.id) }
  }
  if (type === 'SAVE_SERVICE') {
    ensureAdmin(actor)
    if (!payload.name.trim() || !state.departments.some((item) => item.id === payload.departmentId)) throw new Error('Choose an active department and enter a service name.')
    const previous = state.services.find((item) => item.id === payload.id)
    const service = { id: payload.id || `service-${Date.now()}`, name: payload.name.trim(), departmentId: payload.departmentId, duration: Number(payload.duration) || 20, active: payload.active ?? true, bookable: payload.bookable ?? previous?.bookable ?? true, description: payload.description?.trim() ?? previous?.description ?? '' }
    if (state.services.some((item) => item.id !== service.id && item.departmentId === service.departmentId && item.name.toLowerCase() === service.name.toLowerCase())) throw new Error('That service already exists in the selected department.')
    const services = payload.id ? state.services.map((item) => item.id === payload.id ? service : item) : [...state.services, service]
    return { ...state, services, activity: logAction(state, actor, `${payload.id ? 'Updated' : 'Added'} service ${service.name}`, service.departmentId) }
  }
  if (type === 'SAVE_STAFF') {
    ensureAdmin(actor)
    const staffMember = { id: payload.id || `staff-${Date.now()}`, name: payload.name.trim(), email: payload.email.trim(), departmentId: payload.departmentId, active: payload.active ?? true }
    if (!staffMember.name || !staffMember.email || !state.departments.some((item) => item.id === staffMember.departmentId)) throw new Error('Enter staff name, email, and assigned department.')
    if (state.staff.some((item) => item.id !== staffMember.id && item.email.toLowerCase() === staffMember.email.toLowerCase())) throw new Error('A demo staff profile already uses that email.')
    const staff = payload.id ? state.staff.map((item) => item.id === payload.id ? staffMember : item) : [...state.staff, staffMember]
    return { ...state, staff, activity: logAction(state, actor, `${payload.id ? 'Updated' : 'Added'} staff assignment`, staffMember.departmentId) }
  }
  if (type === 'SAVE_SCHEDULE') {
    ensureAdmin(actor)
    const schedule = state.schedules.find((item) => item.id === payload.id)
    if (!schedule) throw new Error('Schedule not found.')
    if (payload.field === 'capacity' && Number(payload.value) < state.appointments.filter((item) => item.date === schedule.date && item.time === schedule.time && ['Pending', 'Confirmed', 'Completed'].includes(item.status)).length) throw new Error('Capacity cannot be lower than appointments already using the slot.')
    return { ...state, schedules: state.schedules.map((item) => item.id === payload.id ? { ...item, [payload.field]: payload.value } : item), activity: logAction(state, actor, `${payload.field === 'published' ? (payload.value ? 'Published' : 'Unpublished') : 'Updated'} schedule ${schedule.date} ${schedule.time}`, schedule.departmentId) }
  }
  if (type === 'CREATE_SCHEDULE') {
    ensureAdmin(actor)
    if (!state.departments.some((item) => item.id === payload.departmentId && item.active) || !payload.date || payload.date < manilaDateString() || !payload.time || Number(payload.capacity) < 1) throw new Error('Choose an active department, today or a future date, time, and positive capacity.')
    if (state.schedules.some((item) => item.departmentId === payload.departmentId && item.date === payload.date && item.time === payload.time)) throw new Error('A schedule already exists for that department, date, and time.')
    const schedule = { id: `schedule-${Date.now()}`, departmentId: payload.departmentId, date: payload.date, time: payload.time, capacity: Number(payload.capacity), published: false, enabled: true }
    return { ...state, schedules: [...state.schedules, schedule].sort((a, b) => `${a.date}${a.time}`.localeCompare(`${b.date}${b.time}`)), activity: logAction(state, actor, `Prepared ${schedule.date} ${schedule.time} schedule`, schedule.departmentId) }
  }
  if (type === 'SAVE_PERIOD') {
    ensureAdmin(actor)
    if (payload.open && !payload.published) throw new Error('An open booking period must be published.')
    const current = state.bookingPeriods.find((item) => item.month === payload.month)
    const bookingPeriods = current ? state.bookingPeriods.map((item) => item.month === payload.month ? { ...item, published: payload.published, open: payload.open } : item) : [...state.bookingPeriods, { month: payload.month, published: payload.published, open: payload.open }]
    return { ...state, bookingPeriods, activity: logAction(state, actor, `${payload.open ? 'Opened' : 'Closed'} booking period ${payload.month}`) }
  }
  if (type === 'CREATE_PERIOD') {
    ensureAdmin(actor)
    const monthNumber = Number(payload.month?.slice(5))
    if (!/^\d{4}-\d{2}$/.test(payload.month || '') || monthNumber < 1 || monthNumber > 12 || state.bookingPeriods.some((item) => item.month === payload.month)) throw new Error('Choose a valid month that is not already configured.')
    return { ...state, bookingPeriods: [...state.bookingPeriods, { month: payload.month, published: false, open: false }].sort((a, b) => a.month.localeCompare(b.month)), activity: logAction(state, actor, `Prepared booking period ${payload.month}`) }
  }
  if (type === 'ANNOUNCEMENT') {
    ensureAdmin(actor)
    if (!payload.title.trim() || !payload.message.trim()) throw new Error('Enter an announcement title and message.')
    return { ...state, announcements: [{ id: `ann-${Date.now()}`, title: payload.title.trim(), message: payload.message.trim(), active: true }, ...state.announcements], activity: logAction(state, actor, `Published announcement: ${payload.title.trim()}`) }
  }
  if (type === 'SETTINGS') {
    ensureAdmin(actor)
    return { ...state, settings: { ...state.settings, ...payload } }
  }
  throw new Error(`Unknown demo action: ${type}`)
}

export function useDemoStore() {
  const [state, setState] = useState(readDemoState)
  const stateRef = useRef(state)
  useEffect(() => {
    stateRef.current = state
    try { localStorage.setItem(DEMO_STORAGE_KEY, JSON.stringify(state)) } catch { /* Demo still works in memory when storage is disabled. */ }
  }, [state])
  useEffect(() => {
    const syncOtherTab = (event) => {
      if (event.key !== DEMO_STORAGE_KEY || !event.newValue) return
      try {
        const next = JSON.parse(event.newValue)
        if (next?.version === 2) { stateRef.current = next; setState(next) }
      } catch { /* Ignore malformed storage events; this tab keeps its current state. */ }
    }
    window.addEventListener('storage', syncOtherTab)
    return () => window.removeEventListener('storage', syncOtherTab)
  }, [])
  const actions = {
    run(type, payload = {}, actor) {
      const next = demoReducer(stateRef.current, { type, payload, actor })
      stateRef.current = next
      setState(next)
    },
    reset() {
      const next = createInitialDemoState()
      stateRef.current = next
      setState(next)
    },
  }
  return { state, ...actions }
}

export function getSlotUsage(state, schedule) {
  return state.appointments.filter((item) => item.date === schedule.date && item.time === schedule.time && item.departmentId === schedule.departmentId && ['Pending', 'Confirmed', 'Completed'].includes(item.status)).length
}

export function getDepartmentQueue(state, departmentId) {
  return state.queues.filter((item) => item.departmentId === departmentId).sort((a, b) => a.order - b.order)
}

export function getQueueCounts(queues) {
  return Object.fromEntries(['Waiting', 'Serving', 'Completed', 'Skipped', 'No-show'].map((status) => [status, queues.filter((item) => item.status === status).length]))
}

export function getPublicQueueSnapshot(state) {
  return state.departments.filter((department) => department.active).map((department) => {
    const queues = getDepartmentQueue(state, department.id)
    const waiting = queues.filter((item) => item.status === 'Waiting').sort((a, b) => a.order - b.order)
    return {
      departmentId: department.id,
      departmentName: department.name,
      prefix: department.prefix,
      color: department.color,
      servingNumber: queues.find((item) => item.status === 'Serving')?.number || null,
      nextNumbers: waiting.slice(0, 3).map((item) => item.number),
      waitingCount: waiting.length,
    }
  })
}
