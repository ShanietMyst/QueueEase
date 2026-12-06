import { describe, expect, it, vi } from 'vitest'
import {
  APPOINTMENT_CAPACITY_STATUSES,
  classifyAppointmentDate,
  createAppointmentAvailabilityGateway,
  createCalendarTestFixtures,
  getEligibleSlotsForDate,
  getRemainingCapacityForSlot,
  unconfiguredAppointmentAvailability,
} from './appointmentAvailability'

const today = '2026-12-02'
const now = new Date('2026-12-02T04:00:00.000Z')
const fixtures = createCalendarTestFixtures({ today, now })
const byId = (id) => fixtures.schedules.find((schedule) => schedule.scheduleId === id)
const day = (number) => `${fixtures.month}-${String(number).padStart(2, '0')}`

describe('appointment calendar availability rules', () => {
  it('labels fixtures clearly and keeps them separate from hospital data', () => {
    expect(fixtures.label).toMatch(/TEST FIXTURES ONLY/)
    expect(fixtures.schedules.every((schedule) => schedule.departmentId.startsWith('TEST-DEPARTMENT-'))).toBe(true)
    expect(fixtures.schedules.every((schedule) => schedule.serviceId.startsWith('TEST-SERVICE-'))).toBe(true)
    expect(fixtures.departments.every((department) => department.name.startsWith('Test Department '))).toBe(true)
    expect(fixtures.services.every((service) => service.name.startsWith('Test Service '))).toBe(true)
  })

  it('marks a date green when one published slot has capacity even if another slot is full', () => {
    const result = classifyAppointmentDate({ date: day(2), schedules: fixtures.schedules, today, now })
    expect(result.status).toBe('available')
    expect(result.reason).toBe('remaining_capacity')
    expect(result.slots).toHaveLength(1)
    expect(result.slots.map((slot) => slot.remainingCapacity)).toEqual([2])
    expect(getEligibleSlotsForDate({ date: day(2), schedules: fixtures.schedules, today, now }).map((slot) => slot.scheduleId))
      .toEqual(['fixture-green-open-slot'])
  })

  it('marks a date red when all published eligible slots are full', () => {
    expect(classifyAppointmentDate({ date: day(3), schedules: fixtures.schedules, today, now })).toEqual({
      status: 'full',
      reason: 'capacity_full',
      slots: [],
    })
  })

  it('marks a published and open disabled schedule red, without exposing a slot', () => {
    const result = classifyAppointmentDate({ date: day(5), schedules: [byId('fixture-red-disabled')], today, now })
    expect(result).toEqual({ status: 'full', reason: 'administrator_disabled', slots: [] })
    expect(getEligibleSlotsForDate({ date: day(5), schedules: [byId('fixture-red-disabled')], today, now })).toEqual([])
  })

  it('exposes only published, open, enabled schedules as slots on a genuinely bookable date', () => {
    const bookable = byId('fixture-green-open-slot')
    const rows = [
      bookable,
      { ...byId('fixture-gray-unpublished'), date: bookable.date },
      { ...byId('fixture-gray-period-closed'), date: bookable.date },
      { ...byId('fixture-red-disabled'), date: bookable.date },
    ]

    expect(classifyAppointmentDate({ date: bookable.date, schedules: rows, today, now }).status).toBe('available')
    expect(getEligibleSlotsForDate({ date: bookable.date, schedules: rows, today, now }).map((slot) => slot.scheduleId))
      .toEqual(['fixture-green-open-slot'])
  })

  it('fails closed for a published schedule with unknown enabled state', () => {
    const unknownState = { ...byId('fixture-red-disabled'), isEnabled: undefined }
    expect(classifyAppointmentDate({ date: day(5), schedules: [unknownState], today, now })).toEqual({
      status: 'unavailable',
      reason: 'unavailable',
      slots: [],
    })
  })

  it('keeps a date green when one enabled slot has capacity and another published slot is disabled', () => {
    const result = classifyAppointmentDate({
      date: day(2),
      schedules: [byId('fixture-green-open-slot'), { ...byId('fixture-red-disabled'), date: day(2) }],
      today,
      now,
    })
    expect(result.status).toBe('available')
    expect(result.slots.map((slot) => slot.scheduleId)).toContain('fixture-green-open-slot')
    expect(result.slots.map((slot) => slot.scheduleId)).not.toContain('fixture-red-disabled')
  })

  it('isolates availability by the selected fixture department and service', () => {
    const selectedA = fixtures.schedules.filter((schedule) => schedule.departmentId === 'TEST-DEPARTMENT-A' && schedule.serviceId === 'TEST-SERVICE-A')
    const selectedB = fixtures.schedules.filter((schedule) => schedule.departmentId === 'TEST-DEPARTMENT-B' && schedule.serviceId === 'TEST-SERVICE-B')
    expect(classifyAppointmentDate({ date: day(11), schedules: selectedA, today, now }).status).toBe('unavailable')
    expect(classifyAppointmentDate({ date: day(11), schedules: selectedB, today, now }).status).toBe('available')
  })

  it.each([
    ['no schedule', day(10), []],
    ['unpublished schedule', day(4), [byId('fixture-gray-unpublished')]],
    ['closed booking period', day(6), [byId('fixture-gray-period-closed')]],
    ['outside booking window', day(7), [byId('fixture-gray-outside-window')]],
    ['expired booking deadline', day(8), [byId('fixture-gray-deadline-passed')]],
  ])('marks %s gray and does not expose bookable slots', (_reason, date, schedules) => {
    const result = classifyAppointmentDate({ date, schedules, today, now })
    expect(result.status).toBe('unavailable')
    if (_reason === 'unpublished schedule') expect(result.reason).toBe('schedule_unpublished')
    if (_reason === 'closed booking period') expect(result.reason).toBe('booking_period_closed')
    expect(result.slots).toEqual([])
  })

  it('keeps past dates gray, including dates with completed appointment history', () => {
    const completed = byId('fixture-gray-past-completed')
    const result = classifyAppointmentDate({ date: completed.date, schedules: [completed], today, now })
    expect(result.status).toBe('unavailable')
    expect(result.reason).toBe('past_date')
    expect(result.slots).toEqual([])
  })

  it('counts pending and confirmed reservations while released statuses do not use capacity', () => {
    expect(APPOINTMENT_CAPACITY_STATUSES).toEqual(['Pending', 'Confirmed'])
    expect(getRemainingCapacityForSlot({
      capacity: 5,
      appointments: [
        { status: 'Pending' },
        { status: 'Confirmed' },
        { status: 'Rejected' },
        { status: 'Cancelled' },
      ],
    })).toBe(3)
  })

  it('uses backend supplied reserved counts without requiring patient appointment rows', () => {
    expect(getRemainingCapacityForSlot({ capacity: 10, reservedCount: 7 })).toBe(3)
  })

  it('does not infer capacity or availability when backend capacity fields are missing', () => {
    const missingCapacity = { ...byId('fixture-green-open-slot'), capacity: null, remainingCapacity: null }
    expect(classifyAppointmentDate({ date: missingCapacity.date, schedules: [missingCapacity], today, now })).toEqual({
      status: 'unavailable',
      reason: 'unavailable',
      slots: [],
    })
  })

  it('does not label a date full when another enabled schedule has unknown capacity', () => {
    const full = byId('fixture-green-full-slot')
    const unknown = { ...byId('fixture-green-open-slot'), capacity: null, remainingCapacity: null }
    expect(classifyAppointmentDate({ date: day(2), schedules: [full, unknown], today, now })).toEqual({
      status: 'unavailable',
      reason: 'unavailable',
      slots: [],
    })
  })

  it('requires consistent integer capacity, booked, and remaining values from backend rows', () => {
    const date = day(12)
    const backendRow = (capacityFields) => ({
      scheduleId: '9007199254740993',
      date,
      timeSlot: '09:00',
      isPublished: true,
      isEnabled: true,
      bookingPeriod: { isPublished: true, isOpen: true, startDate: `${fixtures.month}-01`, endDate: `${fixtures.month}-28` },
      ...capacityFields,
    })
    const validPartial = backendRow({ capacity: 3, reservedCount: 2, remainingCapacity: 1 })
    const validFull = backendRow({ capacity: 3, reservedCount: 3, remainingCapacity: 0 })

    expect(classifyAppointmentDate({ date, schedules: [validPartial], today, now }).status).toBe('available')
    expect(getEligibleSlotsForDate({ date, schedules: [validPartial], today, now })).toMatchObject([
      { scheduleId: '9007199254740993', remainingCapacity: 1 },
    ])
    expect(classifyAppointmentDate({ date, schedules: [validFull], today, now })).toMatchObject({
      status: 'full',
      reason: 'capacity_full',
    })

    const invalidRows = [
      backendRow({ capacity: 3, reservedCount: 0, remainingCapacity: 1 }),
      backendRow({ capacity: 3, reservedCount: 0, remainingCapacity: 4 }),
      backendRow({ capacity: 3, reservedCount: 4, remainingCapacity: -1 }),
      backendRow({ capacity: 3, remainingCapacity: 3 }),
      backendRow({ capacity: '', reservedCount: '', remainingCapacity: '' }),
      backendRow({ capacity: 3, reservedCount: 1.5, remainingCapacity: 1.5 }),
      backendRow({ capacity: 3, reservedCount: 0, remainingCapacity: Number.POSITIVE_INFINITY }),
      backendRow({ capacity: 3, reservedCount: -1, remainingCapacity: 4 }),
    ]

    for (const row of invalidRows) {
      expect(classifyAppointmentDate({ date, schedules: [row], today, now }).status).toBe('unavailable')
      expect(getEligibleSlotsForDate({ date, schedules: [row], today, now })).toEqual([])
    }
  })

  it('never treats a state-only null schedule row as a slot', () => {
    const stateOnly = {
      scheduleId: null,
      date: day(2),
      timeSlot: '09:00',
      capacity: 10,
      reservedCount: 0,
      remainingCapacity: 10,
      isPublished: true,
      isEnabled: true,
      bookingPeriod: { isPublished: true, isOpen: true, startDate: `${fixtures.month}-01`, endDate: `${fixtures.month}-28` },
    }
    expect(classifyAppointmentDate({ date: day(2), schedules: [stateOnly], today, now })).toEqual({
      status: 'unavailable',
      reason: 'unavailable',
      slots: [],
    })
    expect(getEligibleSlotsForDate({ date: day(2), schedules: [stateOnly], today, now })).toEqual([])
  })

  it('keeps a genuinely available date green alongside a neutral state-only row', () => {
    const openSlot = byId('fixture-green-open-slot')
    const stateOnly = {
      scheduleId: null,
      date: day(2),
      isPublished: false,
      isEnabled: null,
      bookingPeriod: { isPublished: true, isOpen: true, startDate: `${fixtures.month}-01`, endDate: `${fixtures.month}-28` },
    }
    const result = classifyAppointmentDate({ date: day(2), schedules: [stateOnly, openSlot], today, now })
    expect(result.status).toBe('available')
    expect(result.slots.map((slot) => slot.scheduleId)).toContain(openSlot.scheduleId)
    expect(result.slots.map((slot) => slot.scheduleId)).not.toContain(null)
  })

  it('returns only eligible slots for a green date and orders them by start time', () => {
    const slots = getEligibleSlotsForDate({ date: day(2), schedules: fixtures.schedules, today, now })
    expect(slots.map((slot) => slot.scheduleId)).toEqual(['fixture-green-open-slot'])
  })

  it('uses Manila business date for the default today boundary', () => {
    const past = byId('fixture-gray-past-completed')
    const result = classifyAppointmentDate({ date: past.date, schedules: [past], now: new Date('2026-12-01T16:30:00.000Z') })
    expect(result.status).toBe('unavailable')
    expect(result.reason).toBe('past_date')
  })
})

describe('backend availability interface', () => {
  it('fails closed while no verified backend adapter is configured', async () => {
    await expect(unconfiguredAppointmentAvailability.loadAvailability({
      departmentId: 'TEST-DEPARTMENT-ONLY', serviceId: 'TEST-SERVICE-ONLY', month: fixtures.month,
    })).rejects.toThrow(/not connected/i)
    await expect(unconfiguredAppointmentAvailability.bookAppointment({})).rejects.toThrow(/not connected/i)
  })

  it('validates the department, service, and month before requesting availability', async () => {
    const loadAvailability = vi.fn()
    const gateway = createAppointmentAvailabilityGateway({ loadAvailability, bookAppointment: vi.fn() })
    await expect(gateway.loadAvailability({ serviceId: 'TEST-SERVICE-ONLY', month: fixtures.month })).rejects.toThrow(/department/i)
    expect(loadAvailability).not.toHaveBeenCalled()
  })

  it('passes normalized availability requests to the injected adapter', async () => {
    const rows = [{ scheduleId: 'server-slot', reservedCount: 1, capacity: 2 }]
    const loadAvailability = vi.fn().mockResolvedValue(rows)
    const gateway = createAppointmentAvailabilityGateway({ loadAvailability, bookAppointment: vi.fn() })
    const request = { departmentId: 'department-id', serviceId: 'service-id', month: fixtures.month }
    await expect(gateway.loadAvailability(request)).resolves.toBe(rows)
    expect(loadAvailability).toHaveBeenCalledWith(request)
  })

  it('validates all booking identifiers before calling the injected adapter', async () => {
    const bookAppointment = vi.fn()
    const gateway = createAppointmentAvailabilityGateway({ loadAvailability: vi.fn(), bookAppointment })
    await expect(gateway.bookAppointment({ serviceId: 'service-id', scheduleId: 'slot-id' })).rejects.toThrow(/department/i)
    expect(bookAppointment).not.toHaveBeenCalled()
  })
})
