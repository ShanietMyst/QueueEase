import { describe, expect, it } from 'vitest'
import {
  createCalendarCells,
  getAvailableTimeSlots,
  getDateAvailability,
  getRemainingCapacity,
  isDateBookable,
} from './bookingCalendar'

describe('booking calendar', () => {
  it('creates complete calendar rows and handles leap February', () => {
    const cells = createCalendarCells(2024, 1)

    expect(cells).toHaveLength(35)
    expect(cells[4]).toBe(1)
    expect(cells.filter(Boolean)).toHaveLength(29)
    expect(cells.filter(Boolean).at(-1)).toBe(29)
  })

  it('keeps returned order while excluding full, unavailable, and other-date schedules', () => {
    const schedules = [
      { service_date: '2026-03-08', time_slot: '10:00', remaining: 0, is_available: true, is_published: true },
      { service_date: '2026-03-08', time_slot: '13:00', remaining: 2, is_available: false, is_published: true },
      { service_date: '2026-03-08', time_slot: '09:00', remaining: 1, is_available: true, is_published: true },
      { service_date: '2026-03-08', time_slot: '11:00', remaining: 3, is_available: true, is_published: true },
      { service_date: '2026-03-09', time_slot: '08:00', remaining: 1, is_available: true, is_published: true },
    ]

    expect(getAvailableTimeSlots(schedules, '2026-03-08').map(({ time_slot }) => time_slot)).toEqual(['09:00', '11:00'])
  })

  it('distinguishes available, fully booked, and dates without available times', () => {
    const schedules = [
      { service_date: '2026-03-08', remaining: 1, is_available: true, is_published: true },
      { service_date: '2026-03-09', remaining: 0, is_available: true, is_published: true },
      { service_date: '2026-03-10', remaining: 3, is_available: false, is_published: true },
      { service_date: '2026-03-12', remaining: 4, is_available: true, is_published: false },
    ]

    expect(getDateAvailability(schedules, '2026-03-08')).toBe('available')
    expect(getDateAvailability(schedules, '2026-03-09')).toBe('full')
    expect(getDateAvailability(schedules, '2026-03-10')).toBe('full')
    expect(getDateAvailability(schedules, '2026-03-12')).toBe('unavailable')
    expect(getDateAvailability(schedules, '2026-03-11')).toBe('unavailable')
    expect(isDateBookable(schedules, '2026-03-08')).toBe(true)
    expect(isDateBookable(schedules, '2026-03-09')).toBe(false)
    expect(isDateBookable(schedules, '2026-03-10')).toBe(false)
    expect(isDateBookable(schedules, '2026-03-12')).toBe(false)
  })

  it('sums remaining capacity across only published, enabled slots', () => {
    const schedules = [
      { service_date: '2026-03-08', remaining: 2, is_available: true, is_published: true },
      { service_date: '2026-03-08', remaining: 3, is_available: true, is_published: true },
      { service_date: '2026-03-08', remaining: 5, is_available: false, is_published: true },
      { service_date: '2026-03-08', remaining: 7, is_available: true, is_published: false },
      { service_date: '2026-03-09', remaining: 9, is_available: true, is_published: true },
    ]

    expect(getRemainingCapacity(schedules, '2026-03-08')).toBe(5)
  })

  it('keeps dates with no published schedules neutral and non-bookable', () => {
    const unpublishedOnly = [
      { service_date: '2026-03-08', remaining: 4, is_available: true, is_published: false },
    ]

    expect(getDateAvailability(unpublishedOnly, '2026-03-08')).toBe('unavailable')
    expect(getDateAvailability([], '2026-03-09')).toBe('unavailable')
    expect(isDateBookable(unpublishedOnly, '2026-03-08')).toBe(false)
    expect(isDateBookable([], '2026-03-09')).toBe(false)
  })
})
