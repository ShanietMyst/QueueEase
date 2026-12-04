export function hasRequiredText(...values) {
  return values.every((value) => typeof value === 'string' && value.trim().length > 0)
}

export function isValidPasswordConfirmation({ password = '', confirm = '' } = {}) {
  return password.length >= 8 && password === confirm
}

export function acquireActionLock(lock) {
  if (lock.current) return null
  lock.current = true
  let released = false
  return () => {
    if (released) return
    released = true
    lock.current = false
  }
}
