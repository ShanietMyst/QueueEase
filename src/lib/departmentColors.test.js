import { describe, expect, it } from 'vitest'
import { DEPARTMENT_COLORS, departmentColorKey } from './departmentColors'

describe('departmentColorKey', () => {
  it('assigns a stable color to the same identifier', () => {
    expect(departmentColorKey('dept-42')).toBe(departmentColorKey('dept-42'))
  })

  it('does not depend on catalog ordering or display name', () => {
    const before = ['dept-a', 'dept-b', 'dept-c'].map(departmentColorKey)
    const after = ['dept-c', 'dept-a', 'dept-b'].map(departmentColorKey)
    expect(before[0]).toBe(after[1])
    expect(before[1]).toBe(after[2])
    expect(before[2]).toBe(after[0])
  })

  it('uses only the display palette for missing and present identifiers', () => {
    expect(DEPARTMENT_COLORS).toContain(departmentColorKey(null))
    expect(DEPARTMENT_COLORS).toContain(departmentColorKey(13))
  })
})
