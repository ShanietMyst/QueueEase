import { manilaDateString } from './businessDate'

export const APPOINTMENT_CAPACITY_STATUSES = Object.freeze(['Pending', 'Confirmed'])

export const APPOINTMENT_BACKEND_UNAVAILABLE_MESSAGE = 'Live appointment availability is not connected. Booking is disabled until the verified backend is configured.'

export const unconfiguredAppointmentAvailability = Object.freeze({
  async loadAvailability() {
    throw new Error(APPOINTMENT_BACKEND_UNAVAILABLE_MESSAGE)
  },
  async bookAppointment() {
    throw new Error(APPOINTMENT_BACKEND_UNAVAILABLE_MESSAGE)
  },
})

/**
 * Keeps UI code independent from Supabase RPC names and response shapes.
 * Implementations must return published schedule rows only, with capacity
 * counts computed by the trusted backend. No local/demo fallback is provided.
 */
export function createAppointmentAvailabilityGateway(adapter) {
  if (!adapter || typeof adapter.loadAvailability !== 'function' || typeof adapter.bookAppointment !== 'function') {
    throw new TypeError('An appointment availability adapter must implement loadAvailability and bookAppointment.')
  }

  return Object.freeze({
    async loadAvailability(request) {
      assertCalendarRequest(request)
      return adapter.loadAvailability(request)
    },
    async bookAppointment(request) {
      if (!request?.departmentId || !request?.serviceId || !request?.scheduleId || !request?.date || !request?.timeSlot) {
        throw new TypeError('A department, service, schedule, date, and time slot are required to book.')
      }
      return adapter.bookAppointment(request)
    },
  })
}

export function classifyAppointmentDate({ date, schedules = [], today = manilaDateString(), now = new Date() }) {
  if (!isDateKey(date) || date < today) return { status: 'unavailable', reason: 'past_date', slots: [] }

  const dateSchedules = schedules.filter((schedule) => schedule.date === date)
  const publishedOpen = dateSchedules
    .filter((schedule) => schedule.date === date && isSchedulePublishedForDate(schedule, date, now))
  const eligible = publishedOpen
    .filter((schedule) => schedule.isEnabled === true)
    .map((schedule) => ({ ...schedule, remainingCapacity: getRemainingCapacityForSlot(schedule) }))
  const explicitlyDisabled = publishedOpen.some((schedule) => schedule.isEnabled === false)

  if (eligible.some((schedule) => schedule.remainingCapacity > 0)) {
    return { status: 'available', reason: 'remaining_capacity', slots: eligible }
  }
  if (eligible.length) return { status: 'full', reason: 'capacity_full', slots: [] }
  if (explicitlyDisabled) return { status: 'full', reason: 'administrator_disabled', slots: [] }
  if (dateSchedules.some((schedule) => schedule.isPublished === false)) {
    return { status: 'unavailable', reason: 'schedule_unpublished', slots: [] }
  }
  if (dateSchedules.some((schedule) => schedule.bookingPeriod?.isPublished === false)) {
    return { status: 'unavailable', reason: 'booking_period_unpublished', slots: [] }
  }
  if (dateSchedules.some((schedule) => schedule.bookingPeriod?.isOpen === false)) {
    return { status: 'unavailable', reason: 'booking_period_closed', slots: [] }
  }
  return { status: 'unavailable', reason: 'unavailable', slots: [] }
}

export function getRemainingCapacityForSlot(schedule) {
  const capacity = Math.max(0, Number(schedule.capacity) || 0)
  const reserved = Number.isFinite(Number(schedule.reservedCount))
    ? Math.max(0, Number(schedule.reservedCount))
    : (schedule.appointments || []).filter((appointment) => APPOINTMENT_CAPACITY_STATUSES.includes(appointment.status)).length
  return Math.max(0, capacity - reserved)
}

export function getEligibleSlotsForDate({ date, schedules = [], today = manilaDateString(), now = new Date() }) {
  if (!isDateKey(date) || date < today) return []
  return schedules
    .filter((schedule) => schedule.date === date && isScheduleEligible(schedule, date, now))
    .map((schedule) => ({ ...schedule, remainingCapacity: getRemainingCapacityForSlot(schedule) }))
    .sort((left, right) => String(left.startTime || '').localeCompare(String(right.startTime || '')))
}

export function createCalendarTestFixtures({ today = manilaDateString(), now = new Date() } = {}) {
  const month = nextMonthKey(today)
  const date = (day) => `${month}-${String(day).padStart(2, '0')}`
  const openPeriod = { isPublished: true, isOpen: true, startDate: `${month}-01`, endDate: `${month}-28` }
  const slot = (scheduleId, day, options = {}) => ({
    scheduleId,
    departmentId: options.departmentId || 'TEST-DEPARTMENT-A',
    departmentName: options.departmentName || 'Test Department A',
    serviceId: options.serviceId || 'TEST-SERVICE-A',
    serviceName: options.serviceName || 'Test Service A',
    date: options.date || date(day),
    startTime: options.startTime || '09:00',
    endTime: options.endTime || '09:30',
    capacity: options.capacity ?? 3,
    appointments: options.appointments || [],
    isPublished: options.isPublished ?? true,
    isEnabled: options.isEnabled ?? true,
    bookingPeriod: options.bookingPeriod || openPeriod,
    bookingDeadline: options.bookingDeadline,
  })
  const fullStatuses = [{ status: 'Pending' }, { status: 'Confirmed' }, { status: 'Confirmed' }]

  return Object.freeze({
    label: 'TEST FIXTURES ONLY — not hospital schedules or real availability',
    month,
    today,
    now,
    departments: Object.freeze([
      Object.freeze({ id: 'TEST-DEPARTMENT-A', name: 'Test Department A' }),
      Object.freeze({ id: 'TEST-DEPARTMENT-B', name: 'Test Department B' }),
    ]),
    services: Object.freeze([
      Object.freeze({ id: 'TEST-SERVICE-A', departmentId: 'TEST-DEPARTMENT-A', name: 'Test Service A' }),
      Object.freeze({ id: 'TEST-SERVICE-B', departmentId: 'TEST-DEPARTMENT-B', name: 'Test Service B' }),
    ]),
    schedules: Object.freeze([
      // Day 2 includes a full slot and a partially reserved slot; the date stays green.
      slot('fixture-green-full-slot', 2, { capacity: 2, appointments: [{ status: 'Pending' }, { status: 'Confirmed' }] }),
      slot('fixture-green-open-slot', 2, { capacity: 3, appointments: [{ status: 'Pending' }, { status: 'Cancelled' }] }),
      slot('fixture-red-full', 3, { appointments: fullStatuses }),
      slot('fixture-gray-unpublished', 4, { isPublished: false }),
      slot('fixture-red-disabled', 5, { isEnabled: false }),
      slot('fixture-gray-period-closed', 6, { bookingPeriod: { ...openPeriod, isOpen: false } }),
      slot('fixture-gray-outside-window', 7, { bookingPeriod: { ...openPeriod, startDate: date(8) } }),
      slot('fixture-gray-deadline-passed', 8, { bookingDeadline: new Date(new Date(now).getTime() - 60_000).toISOString() }),
      slot('fixture-gray-past-completed', 9, { date: previousDate(today), appointments: [{ status: 'Completed' }] }),
      slot('fixture-other-department', 11, {
        departmentId: 'TEST-DEPARTMENT-B',
        departmentName: 'Test Department B',
        serviceId: 'TEST-SERVICE-B',
        serviceName: 'Test Service B',
        appointments: [{ status: 'Pending' }],
      }),
    ]),
  })
}

function isScheduleEligible(schedule, date, now) {
  return schedule.isEnabled === true && isSchedulePublishedForDate(schedule, date, now)
}

function isSchedulePublishedForDate(schedule, date, now) {
  const period = schedule.bookingPeriod
  return schedule.isPublished === true
    && period?.isPublished === true
    && period?.isOpen === true
    && isDateKey(period.startDate)
    && isDateKey(period.endDate)
    && date >= period.startDate
    && date <= period.endDate
    && (!schedule.bookingDeadline || new Date(schedule.bookingDeadline).getTime() > new Date(now).getTime())
}

function assertCalendarRequest(request) {
  if (!request?.departmentId || !request?.serviceId || !/^\d{4}-\d{2}$/.test(request?.month || '')) {
    throw new TypeError('Choose a department, service, and calendar month.')
  }
}

function isDateKey(value) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value || '')) return false
  const [year, month, day] = value.split('-').map(Number)
  const parsed = new Date(Date.UTC(year, month - 1, day))
  return parsed.getUTCFullYear() === year && parsed.getUTCMonth() === month - 1 && parsed.getUTCDate() === day
}

function nextMonthKey(dateKey) {
  const [year, month] = dateKey.slice(0, 7).split('-').map(Number)
  const next = new Date(Date.UTC(year, month, 1))
  return `${next.getUTCFullYear()}-${String(next.getUTCMonth() + 1).padStart(2, '0')}`
}

function previousDate(dateKey) {
  const [year, month, day] = dateKey.split('-').map(Number)
  const previous = new Date(Date.UTC(year, month - 1, day - 1))
  return `${previous.getUTCFullYear()}-${String(previous.getUTCMonth() + 1).padStart(2, '0')}-${String(previous.getUTCDate()).padStart(2, '0')}`
}
