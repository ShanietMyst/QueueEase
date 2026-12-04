export function toManilaTimestamp(localDateTime) {
  if (!localDateTime) return null
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(localDateTime)) {
    throw new Error('Enter a valid Manila date and time.')
  }
  const timestamp = new Date(`${localDateTime}:00+08:00`)
  if (Number.isNaN(timestamp.getTime()) || fromManilaTimestamp(timestamp) !== localDateTime) {
    throw new Error('Enter a valid Manila date and time.')
  }
  return timestamp.toISOString()
}

export function fromManilaTimestamp(value) {
  if (!value) return ''
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return ''
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Manila',
    year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
  }).formatToParts(date)
  const fields = Object.fromEntries(parts.map(({ type, value: partValue }) => [type, partValue]))
  return `${fields.year}-${fields.month}-${fields.day}T${fields.hour}:${fields.minute}`
}

export function csvCell(value) {
  const cell = String(value ?? '')
  const safe = /^\s*[=+\-@]/.test(cell) ? `'${cell}` : cell
  return `"${safe.replaceAll('"', '""')}"`
}
