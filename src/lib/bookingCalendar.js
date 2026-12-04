export function createCalendarCells(year, monthIndex) {
  const firstWeekday = new Date(year, monthIndex, 1).getDay()
  const daysInMonth = new Date(year, monthIndex + 1, 0).getDate()
  const cellCount = Math.ceil((firstWeekday + daysInMonth) / 7) * 7

  return Array.from({ length: cellCount }, (_, index) => {
    const day = index - firstWeekday + 1
    return day > 0 && day <= daysInMonth ? day : null
  })
}

export function getAvailableTimeSlots(schedules, date) {
  return schedules.filter((schedule) => (
    schedule.service_date === date
    && schedule.is_published !== false
    && schedule.is_available
    && Number(schedule.remaining) > 0
  ))
}

export function getDateAvailability(schedules, date) {
  const dateSchedules = schedules.filter((schedule) => schedule.service_date === date)
  if (getAvailableTimeSlots(dateSchedules, date).length) return 'available'
  if (dateSchedules.some((schedule) => schedule.is_published !== false)) return 'full'
  return 'unavailable'
}

export function getRemainingCapacity(schedules, date) {
  return getAvailableTimeSlots(schedules, date).reduce(
    (total, schedule) => total + Math.max(0, Number(schedule.remaining) || 0),
    0,
  )
}

export function isDateBookable(schedules, date) {
  return getDateAvailability(schedules, date) === 'available'
}
