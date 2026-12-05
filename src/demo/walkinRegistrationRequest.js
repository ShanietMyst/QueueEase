function storageKey(staffId) {
  if (!staffId) throw new Error('A signed-in staff account is required for walk-in registration.')
  return `queueease:walkin-request:v1:${staffId}`
}

function normalizedPayload(payload) {
  return JSON.stringify({
    serviceId: String(payload.serviceId || ''),
    fullName: String(payload.fullName || '').trim(),
    contactNumber: String(payload.contactNumber || '').trim(),
    email: String(payload.email || '').trim(),
    requestedPriorityType: payload.requestedPriorityType || 'Regular',
  })
}

async function fingerprint(payload) {
  if (!globalThis.crypto?.subtle) throw new Error('Secure request validation is unavailable in this browser.')
  const bytes = new TextEncoder().encode(normalizedPayload(payload))
  const digest = await globalThis.crypto.subtle.digest('SHA-256', bytes)
  return [...new Uint8Array(digest)].map((value) => value.toString(16).padStart(2, '0')).join('')
}

function readPending(key) {
  const raw = globalThis.sessionStorage.getItem(key)
  if (!raw) return null
  try {
    const value = JSON.parse(raw)
    if (typeof value.requestId === 'string' && typeof value.payloadFingerprint === 'string') return value
  } catch {
    // An incomplete record is retired and replaced with a fresh request below.
  }
  globalThis.sessionStorage.removeItem(key)
  return null
}

export async function prepareWalkinRegistrationRequest(staffId, payload) {
  const key = storageKey(staffId)
  const payloadFingerprint = await fingerprint(payload)
  const pending = readPending(key)
  if (pending && pending.payloadFingerprint !== payloadFingerprint) {
    return { matchesPending: false, requestId: pending.requestId }
  }
  if (pending) return { matchesPending: true, requestId: pending.requestId }

  const requestId = globalThis.crypto.randomUUID()
  globalThis.sessionStorage.setItem(key, JSON.stringify({ requestId, payloadFingerprint }))
  return { matchesPending: true, requestId }
}

export function retireWalkinRegistrationRequest(staffId, requestId) {
  const key = storageKey(staffId)
  const pending = readPending(key)
  if (pending?.requestId === requestId) globalThis.sessionStorage.removeItem(key)
}

export function startNewWalkinRegistrationRequest(staffId) {
  globalThis.sessionStorage.removeItem(storageKey(staffId))
}
