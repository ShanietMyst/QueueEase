/**
 * Contract-neutral injection point for future domain adapters.
 *
 * This module deliberately has no Supabase dependency and defines no table,
 * RPC, or domain operation names. Callers supply isolated adapter objects
 * only after the verified backend contract is available. The active demo
 * application does not use this registry.
 */
export const BACKEND_ADAPTER_DOMAINS = Object.freeze([
  'identity',
  'catalog',
  'patient',
  'availability',
  'staff',
  'administrator',
  'publicDisplay',
])

export class BackendAdapterUnavailableError extends Error {
  constructor(domain, operation) {
    super(`Backend adapter is not configured for ${domain}.${operation}.`)
    this.name = 'BackendAdapterUnavailableError'
    this.domain = domain
    this.operation = operation
  }
}

/**
 * Composes separately implemented domain adapters without coupling the UI to
 * Supabase or assuming operation names before contract verification.
 */
export function createBackendAdapterRegistry(adapters = {}) {
  const supplied = Object.freeze({ ...adapters })

  return Object.freeze({
    isConfigured(domain) {
      assertDomain(domain)
      return Boolean(supplied[domain])
    },
    async invoke(domain, operation, request) {
      assertDomain(domain)
      if (typeof operation !== 'string' || !operation.trim()) {
        throw new TypeError('An adapter operation name is required.')
      }
      const method = supplied[domain]?.[operation]
      if (typeof method !== 'function') {
        throw new BackendAdapterUnavailableError(domain, operation)
      }
      return method(request)
    },
  })
}

function assertDomain(domain) {
  if (!BACKEND_ADAPTER_DOMAINS.includes(domain)) {
    throw new TypeError(`Unknown backend adapter domain: ${domain}.`)
  }
}
