const manilaDateFormatter = new Intl.DateTimeFormat('en', {
  timeZone: 'Asia/Manila',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
})

export function manilaDateString(date = new Date()) {
  const parts = Object.fromEntries(
    manilaDateFormatter.formatToParts(date).map(({ type, value }) => [type, value]),
  )
  return `${parts.year}-${parts.month}-${parts.day}`
}

export function appointmentCheckinDateStatus(appointmentDate, today = manilaDateString()) {
  if (!isDateKey(appointmentDate)) return 'invalid'
  if (appointmentDate < today) return 'past'
  if (appointmentDate > today) return 'future'
  return 'today'
}

function isDateKey(value) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value || '')) return false
  const [year, month, day] = value.split('-').map(Number)
  const parsed = new Date(Date.UTC(year, month - 1, day))
  return parsed.getUTCFullYear() === year
    && parsed.getUTCMonth() === month - 1
    && parsed.getUTCDate() === day
}
