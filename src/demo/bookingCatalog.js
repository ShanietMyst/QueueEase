export function normalizeBookingCatalog(value) {
  const data = typeof value === 'string' ? JSON.parse(value) : value || {}
  return {
    departments: (data.departments || []).map((item) => ({ id: String(item.id), code: item.code, name: item.name, description: item.description || '' })),
    services: (data.services || []).map((item) => ({ id: String(item.id), departmentId: String(item.department_id), code: item.code, name: item.name, description: item.description || '' })),
  }
}

export function bookingCatalogState({ loading, error, catalog }) {
  if (loading) return 'loading'
  if (error) return 'error'
  if (!catalog?.departments?.length || !catalog?.services?.length) return 'empty'
  return 'ready'
}
