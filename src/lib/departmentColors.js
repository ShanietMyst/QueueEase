const DEPARTMENT_COLORS = ['blue', 'teal', 'green', 'violet', 'amber', 'cyan', 'rose', 'indigo']

/** Stable color assignment for a department identifier, independent of list order. */
export function departmentColorKey(identifier) {
  const value = String(identifier ?? '').trim() || 'unassigned'
  let hash = 2166136261
  for (let index = 0; index < value.length; index += 1) {
    hash ^= value.charCodeAt(index)
    hash = Math.imul(hash, 16777619)
  }
  return DEPARTMENT_COLORS[(hash >>> 0) % DEPARTMENT_COLORS.length]
}

export { DEPARTMENT_COLORS }
