const ACTION_LABELS = Object.freeze({
  appointment_confirmed: 'Appointment confirmed',
  appointment_rejected: 'Appointment rejected',
  appointment_cancelled: 'Appointment cancelled',
  appointment_checked_in: 'Appointment checked in',
  booking_period_updated: 'Booking period updated',
  schedule_published: 'Schedule published',
  schedule_unpublished: 'Schedule unpublished',
  schedule_saved: 'Schedule saved',
  department_schedule_saved: 'Department schedule saved',
  checkin_setting_changed: 'Check-in setting changed',
  patient_priority_verified: 'Patient priority verified',
  department_queue_called: 'Next queue number called',
  queue_called: 'Queue number called',
  queue_completed: 'Queue entry completed',
  queue_skipped: 'Queue entry skipped',
  queue_no_show: 'Queue entry marked no-show',
  walkin_registered_and_checked_in: 'Walk-in registered and checked in',
  announcement_published: 'Announcement published',
  system_setting_updated: 'System setting updated',
  user_activated: 'Account activated',
  user_deactivated: 'Account deactivated',
  staff_account_activated: 'Staff account activated',
  staff_account_deactivated: 'Staff account deactivated',
  staff_role_enabled: 'Staff role enabled',
  staff_role_removed: 'Staff role removed',
  profile_updated: 'Profile updated',
})

const ACTOR_LABELS = Object.freeze({
  administrator: 'Administrator',
  staff: 'Staff member',
  user: 'Patient',
  system: 'System',
})

const DETAIL_LABELS = Object.freeze({
  active: 'Account status',
  appointment_id: 'Appointment ID',
  department_id: 'Department ID',
  enabled: 'Check-in',
  is_open: 'Booking period',
  is_published: 'Publication',
  period_month: 'Booking month',
  priority: 'Priority',
  priority_snapshot: 'Queue priority',
  queue_number: 'Queue number',
  recipient_count: 'Recipients',
  schedule_id: 'Schedule ID',
  service_id: 'Service ID',
  setting_name: 'Setting',
  status: 'Status',
  title: 'Title',
  user_id: 'Account ID',
  patient_user_id: 'Patient account ID',
})

function readableValue(key, value) {
  if (typeof value === 'boolean') {
    if (key === 'is_open') return value ? 'Open' : 'Closed'
    if (key === 'is_published') return value ? 'Published' : 'Unpublished'
    if (key === 'enabled' || key === 'active') return value ? 'Enabled' : 'Disabled'
  }
  if (key === 'period_month' && typeof value === 'string' && /^\d{4}-\d{2}/.test(value)) {
    const [year, month] = value.slice(0, 7).split('-').map(Number)
    return new Intl.DateTimeFormat('en-PH', { month: 'long', year: 'numeric', timeZone: 'UTC' })
      .format(new Date(Date.UTC(year, month - 1, 1)))
  }
  return String(value)
}

export function activityActionLabel(action) {
  if (!action) return 'Activity recorded'
  return ACTION_LABELS[action] || action.replaceAll('_', ' ').replace(/\b\w/g, (letter) => letter.toUpperCase())
}

export function activityActorLabel(actorType, actorId) {
  const label = ACTOR_LABELS[actorType] || (actorType ? actorType.replaceAll('_', ' ') : 'Actor not recorded')
  return actorId ? `${label} · ID ${actorId}` : label
}

export function formatActivityDate(value) {
  const date = new Date(value)
  if (!value || Number.isNaN(date.getTime())) return 'Date unavailable'
  return new Intl.DateTimeFormat('en-PH', {
    timeZone: 'Asia/Manila',
    year: 'numeric', month: 'short', day: 'numeric',
    hour: '2-digit', minute: '2-digit',
  }).format(date)
}

export function summarizeActivityDetails(details) {
  if (!details || typeof details !== 'object' || Array.isArray(details)) return 'No additional details recorded.'
  const entries = Object.entries(details)
    .filter(([key, value]) => DETAIL_LABELS[key] && value !== null && value !== undefined)
    .map(([key, value]) => `${DETAIL_LABELS[key]}: ${readableValue(key, value)}`)
  return entries.length ? entries.join(' · ') : 'Additional recorded details are available.'
}

function activityDateKey(value) {
  const date = new Date(value)
  if (!value || Number.isNaN(date.getTime())) return ''
  const parts = new Intl.DateTimeFormat('en', {
    timeZone: 'Asia/Manila', year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(date)
  const values = Object.fromEntries(parts.map(({ type, value: part }) => [type, part]))
  return `${values.year}-${values.month}-${values.day}`
}

export function filterActivityRows(rows, { search = '', action = 'all', date = '' } = {}) {
  const needle = search.trim().toLocaleLowerCase()
  return rows.filter((row) => {
    if (action !== 'all' && row.action !== action) return false
    if (date && activityDateKey(row.created_at) !== date) return false
    if (!needle) return true
    const searchText = [
      activityActionLabel(row.action), activityActorLabel(row.actor_type, row.actor_id),
      row.entity_type, row.entity_id, summarizeActivityDetails(row.details),
    ].filter(Boolean).join(' ').toLocaleLowerCase()
    return searchText.includes(needle)
  })
}
