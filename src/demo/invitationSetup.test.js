import { describe, expect, it } from 'vitest'
import { requiresStaffInvitationPasswordSetup } from './invitationSetup'

describe('staff invitation password setup routing', () => {
  it('routes a signed-in invitation identity without an active profile to password setup', () => {
    expect(requiresStaffInvitationPasswordSetup(
      { user_metadata: { queueease_staff_invitation_id: 'invitation-id' } },
      { role: 'user', is_active: false },
    )).toBe(true)
  })

  it('does not route an already activated staff account back through setup', () => {
    expect(requiresStaffInvitationPasswordSetup(
      { user_metadata: { queueease_staff_invitation_id: 'invitation-id' } },
      { role: 'staff', is_active: true },
    )).toBe(false)
  })

  it('does not treat an ordinary inactive account as a staff invitation', () => {
    expect(requiresStaffInvitationPasswordSetup({ user_metadata: {} }, { role: 'user', is_active: false })).toBe(false)
  })
})
