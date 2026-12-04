import { describe, expect, it } from 'vitest'
import { normalizePhilippineMobile } from './normalizePhilippineMobile.js'

describe('Philippine mobile normalization', () => {
  it('converts supported local and international forms to E.164', () => {
    const expected = '+639123456789'

    expect(normalizePhilippineMobile('0912 345 6789')).toBe(expected)
    expect(normalizePhilippineMobile('912-345-6789')).toBe(expected)
    expect(normalizePhilippineMobile('639123456789')).toBe(expected)
    expect(normalizePhilippineMobile('+63 (912) 345-6789')).toBe(expected)
    expect(normalizePhilippineMobile('09947902379')).toBe('+639947902379')
  })

  it('rejects malformed or unsupported identifiers', () => {
    expect(normalizePhilippineMobile('')).toBeNull()
    expect(normalizePhilippineMobile('+09123456789')).toBeNull()
    expect(normalizePhilippineMobile('0912 345 678')).toBeNull()
    expect(normalizePhilippineMobile('call 09123456789')).toBeNull()
    expect(normalizePhilippineMobile(null)).toBeNull()
  })
})
