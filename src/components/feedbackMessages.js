const INTERNAL_ERROR = /(sqlstate|postgres|postgrest|schema cache|relation .* does not exist|column .* does not exist|function .* does not exist|function public\.|permission denied for (table|function|schema)|row-level security|violates .* constraint|stack trace|\.jsx?:\d+:\d+|query failed|database error)/i

const CHECKIN_ERRORS = Object.freeze({
  CHECKIN_DISABLED: 'Appointment check-in is currently disabled by the hospital. Contact an administrator. (CHECKIN_DISABLED)',
  CHECKIN_DATE_MISMATCH: 'Check-in is available only on the scheduled appointment date. (CHECKIN_DATE_MISMATCH)',
  CONFIRMED_APPOINTMENT_REQUIRED: 'This appointment is no longer confirmed and cannot be checked in. Refresh the appointment list. (CONFIRMED_APPOINTMENT_REQUIRED)',
  DEPARTMENT_SERVICE_NOT_CONFIGURED: 'This appointment does not have a configured department and service. Contact an administrator. (DEPARTMENT_SERVICE_NOT_CONFIGURED)',
  DEPARTMENT_CHECKIN_FORBIDDEN: 'Your account does not have check-in permission for this department. (DEPARTMENT_CHECKIN_FORBIDDEN)',
  APPOINTMENT_ALREADY_CHECKED_IN: 'This appointment already has a queue entry. Refresh the queue before trying again. (APPOINTMENT_ALREADY_CHECKED_IN)',
})

export function userSafeMessage(error) {
  const message = typeof error === 'string' ? error : error?.message
  if (!message) return 'The request could not be completed. Please try again.'
  const checkinCode = Object.keys(CHECKIN_ERRORS).find((code) => message.includes(code))
  if (checkinCode) return CHECKIN_ERRORS[checkinCode]
  if (message.includes('ACTIVE_STAFF_REQUIRED')) return 'This operation requires an active staff account. Sign in again or contact an administrator.'
  if (INTERNAL_ERROR.test(message)) {
    if (/permission denied|row-level security|not authorized|forbidden/i.test(message)) return 'You do not have permission to perform this action.'
    return 'The service could not complete this request. Please try again or contact the hospital administrator.'
  }
  if (/jwt|token.*expired|session.*expired/i.test(message)) return 'Your session has expired. Sign in again to continue.'
  if (/failed to fetch|network|offline|connection/i.test(message)) return 'Connection problem. Check your internet connection and try again.'
  if (/capacity|no longer available|slot.*taken|booking.*full/i.test(message)) return 'This appointment time is no longer available. Refresh the calendar and choose another time.'
  return String(message).replace(/\s+/g, ' ').trim().slice(0, 280)
}

export async function executeOnce(lock, operation) {
  if (lock.current) return false
  lock.current = true
  try {
    return await operation()
  } finally {
    lock.current = false
  }
}

export function runConfirmedAction(confirmed, lock, operation) {
  if (!confirmed) return false
  return executeOnce(lock, operation)
}
