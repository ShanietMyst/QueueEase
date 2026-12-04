import { describe, expect, it, vi } from 'vitest'
import {
  BackendAdapterUnavailableError,
  BACKEND_ADAPTER_DOMAINS,
  createBackendAdapterRegistry,
} from './adapterRegistry'

describe('createBackendAdapterRegistry', () => {
  it('exposes the known frontend domains without configuring any backend', () => {
    const registry = createBackendAdapterRegistry()

    expect(BACKEND_ADAPTER_DOMAINS).toContain('availability')
    expect(registry.isConfigured('patient')).toBe(false)
  })

  it('fails closed when a domain operation is not configured', async () => {
    const registry = createBackendAdapterRegistry()

    await expect(registry.invoke('patient', 'listAppointments', {}))
      .rejects.toBeInstanceOf(BackendAdapterUnavailableError)
  })

  it('delegates to the isolated adapter and returns its result', async () => {
    const request = { patientId: 'sample-only' }
    const operation = vi.fn().mockResolvedValue({ items: [] })
    const registry = createBackendAdapterRegistry({ patient: { listAppointments: operation } })

    expect(registry.isConfigured('patient')).toBe(true)
    await expect(registry.invoke('patient', 'listAppointments', request)).resolves.toEqual({ items: [] })
    expect(operation).toHaveBeenCalledWith(request)
  })

  it('rejects unknown domains and empty operation names', async () => {
    const registry = createBackendAdapterRegistry()

    expect(() => registry.isConfigured('database')).toThrow(TypeError)
    await expect(registry.invoke('patient', '', {})).rejects.toThrow(TypeError)
  })
})
