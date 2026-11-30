export function normalizePhilippineMobile(value) {
  if (typeof value !== 'string') return null

  const compact = value.trim().replace(/[().\s-]/g, '')
  if (!compact || !/^\+?\d+$/.test(compact)) return null

  const hasPlus = compact.startsWith('+')
  const digits = hasPlus ? compact.slice(1) : compact

  if (!hasPlus && /^09\d{9}$/.test(digits)) return `+63${digits.slice(1)}`
  if (!hasPlus && /^9\d{9}$/.test(digits)) return `+63${digits}`
  if (/^639\d{9}$/.test(digits)) return `+${digits}`

  return null
}
