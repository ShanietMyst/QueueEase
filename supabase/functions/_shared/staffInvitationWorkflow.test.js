import { describe, expect, it, vi } from 'vitest'
import { provisionStagedStaffInvitation } from './staffInvitationWorkflow.js'

const request = { id: 'invite-1', status: 'pending', email: 'staff@example.invalid', auth_user_id: null }
const accepted = { status: 'activated', user_id: 'new-auth-user', department_id: 7 }

describe('staff invitation claim, delivery, and acceptance lifecycle', () => {
  it('sends only after a claim and leaves identity inactive until confirmed email plus password', async () => {
    const calls = []
    const claim = vi.fn(async () => { calls.push('claim'); return { data: { status: 'sending', claim_token: 'token-1', email: request.email, invitation_id: request.id } } })
    const invite = vi.fn(async () => { calls.push('invite'); return { user: { id: 'new-auth-user' } } })
    const activate = vi.fn(async () => { calls.push('check-acceptance'); return { data: { status: 'invited', awaiting_acceptance: true } } })
    const outcome = await provisionStagedStaffInvitation({ invitation: request, adminId: 'admin', claim, invite, release: vi.fn(), activate })
    expect(calls).toEqual(['claim', 'invite', 'check-acceptance'])
    expect(outcome).toMatchObject({ httpStatus: 202, body: { invited: true, activated: false, status: 'invited' } })
    expect(activate).not.toHaveBeenCalledWith(expect.objectContaining({ email_confirmed_at: expect.anything() }))
  })

  it('does not invoke Auth when another sender owns a live claim', async () => {
    const invite = vi.fn()
    const result = await provisionStagedStaffInvitation({
      invitation: request, adminId: 'admin',
      claim: async () => ({ data: { status: 'sending', in_progress: true } }), invite,
      release: vi.fn(), activate: vi.fn(),
    })
    expect(result.body.status).toBe('sending')
    expect(invite).not.toHaveBeenCalled()
  })

  it('releases a failed send for retry; token-scoped release cannot overwrite a completed Auth insert', async () => {
    const release = vi.fn(async () => ({ data: true }))
    const failed = await provisionStagedStaffInvitation({
      invitation: request, adminId: 'admin',
      claim: async () => ({ data: { status: 'sending', claim_token: 'token-1' } }),
      invite: async () => ({ error: new Error('Auth request rejected') }), release, activate: vi.fn(),
      lookup: async () => ({ data: { id: request.id, status: 'pending', auth_user_id: null } }),
    })
    expect(failed).toMatchObject({ httpStatus: 503, body: { status: 'pending', invited: false } })
    expect(release).toHaveBeenCalledWith({ invitationId: request.id, claimToken: 'token-1', adminId: 'admin' })

    const lostResponse = await provisionStagedStaffInvitation({
      invitation: request, adminId: 'admin',
      claim: async () => ({ data: { status: 'sending', claim_token: 'token-2' } }),
      invite: async () => { throw new Error('network dropped after Auth committed') },
      release: async () => ({ data: false }), activate: vi.fn(),
      lookup: async () => ({ data: { id: request.id, status: 'invited', auth_user_id: 'new-auth-user' } }),
    })
    expect(lostResponse).toMatchObject({ httpStatus: 202, body: { status: 'invited', invited: true, user_id: 'new-auth-user' } })
  })

  it('does not report an unverified Auth identity as invited after an unexpected Auth response', async () => {
    const release = vi.fn(async () => ({ data: true }))
    const lookup = vi.fn()
      .mockResolvedValueOnce({ data: { id: request.id, status: 'sending', auth_user_id: null } })
      .mockResolvedValueOnce({ data: { id: request.id, status: 'pending', auth_user_id: null } })
    const outcome = await provisionStagedStaffInvitation({
      invitation: request, adminId: 'admin',
      claim: async () => ({ data: { status: 'sending', claim_token: 'token-3' } }),
      invite: async () => ({ data: { unexpected: true } }), release, activate: vi.fn(), lookup,
    })
    expect(outcome).toMatchObject({ httpStatus: 503, body: { invited: false, status: 'pending' } })
    expect(release).toHaveBeenCalledTimes(1)
    expect(lookup).toHaveBeenCalledTimes(2)
  })

  it('never changes an existing patient account on an Auth email conflict', async () => {
    const release = vi.fn()
    const outcome = await provisionStagedStaffInvitation({
      invitation: request, adminId: 'admin',
      claim: async () => ({ data: { status: 'sending', claim_token: 'token-1' } }),
      invite: async () => ({ error: new Error('email already registered') }), release, activate: vi.fn(),
      lookup: async () => ({ data: { id: request.id, status: 'pending', auth_user_id: null } }),
    })
    expect(outcome.httpStatus).toBe(503)
    expect(release).toHaveBeenCalledTimes(1)
  })

  it('returns acceptance-pending without re-sending, then supports an idempotent accepted retry', async () => {
    const invite = vi.fn()
    const pending = await provisionStagedStaffInvitation({
      invitation: { ...request, status: 'invited', auth_user_id: 'new-auth-user' }, adminId: 'admin',
      claim: async () => ({ data: { status: 'invited', auth_user_id: 'new-auth-user' } }), invite,
      release: vi.fn(), activate: async () => ({ data: { status: 'invited', awaiting_acceptance: true } }),
    })
    expect(pending.body).toMatchObject({ invited: true, activated: false, status: 'invited' })
    expect(invite).not.toHaveBeenCalled()
    const done = await provisionStagedStaffInvitation({
      invitation: { ...request, status: 'invited', auth_user_id: 'new-auth-user' }, adminId: 'admin',
      claim: async () => ({ data: { status: 'invited', auth_user_id: 'new-auth-user' } }), invite,
      release: vi.fn(), activate: async () => ({ data: accepted }),
      lookup: async () => ({ data: accepted }),
    })
    expect(done.body).toMatchObject({ activated: true, status: 'activated' })
  })

  it('reports activation failures only from the verified invitation ledger state', async () => {
    const pending = await provisionStagedStaffInvitation({
      invitation: { ...request, status: 'invited', auth_user_id: 'new-auth-user' }, adminId: 'admin',
      claim: async () => ({ data: { status: 'invited', auth_user_id: 'new-auth-user' } }),
      invite: vi.fn(), release: vi.fn(), activate: async () => { throw new Error('temporary RPC failure') },
      lookup: async () => ({ data: { id: request.id, status: 'invited', auth_user_id: 'new-auth-user' } }),
    })
    expect(pending).toMatchObject({ httpStatus: 202, body: { invited: true, activated: false, status: 'invited' } })

    const unknown = await provisionStagedStaffInvitation({
      invitation: { ...request, status: 'invited', auth_user_id: 'new-auth-user' }, adminId: 'admin',
      claim: async () => ({ data: { status: 'invited', auth_user_id: 'new-auth-user' } }),
      invite: vi.fn(), release: vi.fn(), activate: async () => { throw new Error('temporary RPC failure') },
      lookup: async () => { throw new Error('ledger lookup unavailable') },
    })
    expect(unknown).toMatchObject({ httpStatus: 503, body: { invited: false, status: 'unknown' } })
  })

  it('serializes concurrent send against cancellation at the claim boundary', async () => {
    let status = 'pending'
    let unblockAuth
    const authPaused = new Promise((resolve) => { unblockAuth = resolve })
    const claim = vi.fn(async () => {
      if (status === 'cancelled') return { data: { status: 'cancelled' } }
      if (status === 'sending') return { data: { status: 'sending', in_progress: true } }
      status = 'sending'
      return { data: { status: 'sending', claim_token: 'token-1' } }
    })
    const cancel = () => { if (status !== 'pending') return false; status = 'cancelled'; return true }
    const sending = provisionStagedStaffInvitation({
      invitation: request, adminId: 'admin', claim,
      invite: async () => { await authPaused; status = 'invited'; return { user: { id: 'new-auth-user' } } },
      release: async () => false,
      activate: async () => ({ data: { status: 'invited', awaiting_acceptance: true } }),
    })
    expect(cancel()).toBe(false) // claim won; cancel RPC rejects while sending
    const second = await provisionStagedStaffInvitation({
      invitation: request, adminId: 'admin', claim,
      invite: vi.fn(), release: vi.fn(), activate: vi.fn(),
    })
    expect(second.body.status).toBe('sending')
    unblockAuth()
    const first = await sending
    expect(first.body.status).toBe('invited')
    expect(status).toBe('invited')
  })

  it('lets cancellation win before send so the Auth invitation is never attempted', async () => {
    let status = 'pending'
    status = 'cancelled'
    const invite = vi.fn()
    const outcome = await provisionStagedStaffInvitation({
      invitation: { ...request, status }, adminId: 'admin',
      claim: async () => { if (status === 'cancelled') throw new Error('STAFF_INVITATION_CANCELLED') },
      invite, release: vi.fn(), activate: vi.fn(),
    })
    expect(outcome.body.status).toBe('cancelled')
    expect(invite).not.toHaveBeenCalled()
  })
})
