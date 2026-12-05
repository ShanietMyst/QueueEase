import { beforeEach, describe, expect, it, vi } from 'vitest'
import {
  prepareWalkinRegistrationRequest,
  retireWalkinRegistrationRequest,
  startNewWalkinRegistrationRequest,
} from './walkinRegistrationRequest'

function memorySessionStorage() {
  const values = new Map()
  return {
    getItem: (key) => values.get(key) ?? null,
    setItem: (key, value) => values.set(key, String(value)),
    removeItem: (key) => values.delete(key),
    clear: () => values.clear(),
    values,
  }
}

const patientPayload = {
  serviceId: '41',
  fullName: 'Example Patient',
  contactNumber: '09123456789',
  email: 'patient@example.invalid',
  requestedPriorityType: 'PWD',
}

describe('walk-in registration request lifecycle', () => {
  let storage

  beforeEach(() => {
    storage = memorySessionStorage()
    vi.stubGlobal('sessionStorage', storage)
  })

  it('reuses the same id for an identical payload after a simulated reload', async () => {
    const first = await prepareWalkinRegistrationRequest('staff-a', patientPayload)
    const afterReload = await prepareWalkinRegistrationRequest('staff-a', { ...patientPayload })

    expect(first.matchesPending).toBe(true)
    expect(afterReload).toEqual(first)
  })

  it('rejects a changed payload under the pending id and isolates staff users', async () => {
    const first = await prepareWalkinRegistrationRequest('staff-a', patientPayload)
    const changed = await prepareWalkinRegistrationRequest('staff-a', { ...patientPayload, fullName: 'Different Patient' })
    const otherStaff = await prepareWalkinRegistrationRequest('staff-b', patientPayload)

    expect(changed).toEqual({ matchesPending: false, requestId: first.requestId })
    expect(otherStaff.matchesPending).toBe(true)
    expect(otherStaff.requestId).not.toBe(first.requestId)
  })

  it('persists only a request id and payload fingerprint, not patient fields', async () => {
    await prepareWalkinRegistrationRequest('staff-a', patientPayload)
    const stored = [...storage.values.values()][0]

    expect(stored).not.toContain(patientPayload.fullName)
    expect(stored).not.toContain(patientPayload.contactNumber)
    expect(stored).not.toContain(patientPayload.email)
    expect(JSON.parse(stored)).toEqual(expect.objectContaining({
      requestId: expect.any(String),
      payloadFingerprint: expect.any(String),
    }))
  })

  it('retires a successful request and assigns a new id to a new registration', async () => {
    const first = await prepareWalkinRegistrationRequest('staff-a', patientPayload)
    retireWalkinRegistrationRequest('staff-a', first.requestId)
    const next = await prepareWalkinRegistrationRequest('staff-a', patientPayload)

    expect(next.matchesPending).toBe(true)
    expect(next.requestId).not.toBe(first.requestId)
  })

  it('explicitly clears an uncertain pending request only when the user starts a new one', async () => {
    const first = await prepareWalkinRegistrationRequest('staff-a', patientPayload)
    startNewWalkinRegistrationRequest('staff-a')
    const next = await prepareWalkinRegistrationRequest('staff-a', patientPayload)

    expect(next.requestId).not.toBe(first.requestId)
  })
})
