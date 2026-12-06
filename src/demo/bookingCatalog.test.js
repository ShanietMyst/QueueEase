import { describe, expect, it } from 'vitest'
import { bookingCatalogState, normalizeBookingCatalog } from './bookingCatalog'

describe('patient booking catalog states', () => {
  it('normalizes the catalog returned by the backend', () => {
    expect(normalizeBookingCatalog({ departments: [{ id: 2, name: 'Dental' }], services: [{ id: 8, department_id: 2, name: 'Consultation' }] }))
      .toEqual({ departments: [{ id: '2', code: undefined, name: 'Dental', description: '' }], services: [{ id: '8', departmentId: '2', code: undefined, name: 'Consultation', description: '' }] })
  })

  it('distinguishes request failure from a successfully loaded empty catalog', () => {
    const empty = { departments: [], services: [] }
    expect(bookingCatalogState({ loading: false, error: 'network failed', catalog: empty })).toBe('error')
    expect(bookingCatalogState({ loading: false, error: '', catalog: empty })).toBe('empty')
    expect(bookingCatalogState({ loading: true, error: '', catalog: empty })).toBe('loading')
    expect(bookingCatalogState({ loading: false, error: '', catalog: { departments: [{ id: '1' }], services: [{ id: '2' }] } })).toBe('ready')
  })
})
