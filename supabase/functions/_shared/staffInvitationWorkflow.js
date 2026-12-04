const valueOf = (result) => {
  if (result?.error) throw result.error
  return result?.data ?? result
}

export async function provisionStagedStaffInvitation({ invitation, adminId, claim, invite, release, activate, lookup }) {
  if (invitation.status === 'activated') {
    return { httpStatus: 200, body: { invited: true, activated: true, status: 'activated', user_id: invitation.auth_user_id } }
  }

  let claimResult
  try { claimResult = valueOf(await claim({ invitationId: invitation.id, adminId })) } catch (error) {
    if (String(error?.message || error).includes('CANCELLED')) {
      return { httpStatus: 409, body: { invited: false, activated: false, status: 'cancelled', error: 'This invitation was cancelled.' } }
    }
    return { httpStatus: 503, body: { invited: false, status: invitation.status, error: 'The invitation could not be claimed safely. Refresh Staff Management and retry.' } }
  }
  if (claimResult?.status === 'sending' && claimResult.in_progress) {
    return { httpStatus: 202, body: { invited: false, activated: false, status: 'sending', error: 'Another send attempt is already in progress. Refresh shortly.' } }
  }
  if (claimResult?.status === 'cancelled') {
    return { httpStatus: 409, body: { invited: false, activated: false, status: 'cancelled', error: 'This invitation was cancelled.' } }
  }

  let authUserId = claimResult?.auth_user_id || invitation.auth_user_id || null
  const shouldSend = claimResult?.status === 'sending' && Boolean(claimResult?.claim_token)
  if (shouldSend) {
    try {
      const result = await invite({ ...claimResult, id: invitation.id, claim_token: claimResult.claim_token })
      if (result?.error || !result?.user?.id) throw result?.error || new Error('AUTH_INVITE_NO_USER')
      authUserId = result.user.id
    } catch {
      // Auth may have committed even when its response was lost. Check the
      // invitation ledger before releasing the lease or telling the admin it
      // is safe to resend.
      const recorded = await readInvitation(lookup, invitation.id)
      if (recorded?.auth_user_id && ['invited', 'activated'].includes(recorded.status)) {
        authUserId = recorded.auth_user_id
      } else {
        // A token-scoped release cannot overwrite a trigger-linked identity.
        // If the Auth insert is still in flight, its trigger will reject an
        // expired/released claim instead of creating an untracked identity.
        try { await release({ invitationId: invitation.id, claimToken: claimResult.claim_token, adminId }) } catch { /* lease expires for later retry */ }
        const afterRelease = await readInvitation(lookup, invitation.id)
        if (afterRelease?.auth_user_id && ['invited', 'activated'].includes(afterRelease.status)) {
          authUserId = afterRelease.auth_user_id
        } else {
          return {
            httpStatus: afterRelease?.status === 'pending' ? 503 : 202,
            body: {
              invited: false,
              activated: false,
              status: afterRelease?.status || 'unknown',
              error: 'Auth did not confirm whether the invitation was sent. Refresh Staff Management and verify its status before retrying.',
            },
          }
        }
      }
    }
  }

  if (!authUserId) return { httpStatus: 503, body: { invited: false, activated: false, status: 'pending', error: 'The invitation state could not be verified. Refresh Staff Management before retrying.' } }
  try {
    const activation = valueOf(await activate({ invitationId: invitation.id, authUserId, adminId }))
    if (activation?.status === 'activated') return { httpStatus: invitation.status === 'invited' ? 200 : 201, body: { invited: true, activated: true, ...activation } }
    if (activation?.status === 'invited' || activation?.awaiting_acceptance) {
      return { httpStatus: 202, body: { invited: true, activated: false, status: 'invited', user_id: authUserId, error: 'Invitation sent. Staff access will start after the staff member confirms their email and sets a password.' } }
    }
    throw new Error('INVITATION_STATE_UNVERIFIED')
  } catch {
    const recorded = await readInvitation(lookup, invitation.id)
    if (recorded?.auth_user_id === authUserId && recorded.status === 'activated') {
      return { httpStatus: 200, body: { invited: true, activated: true, status: 'activated', user_id: authUserId } }
    }
    if (recorded?.auth_user_id === authUserId && recorded.status === 'invited') {
      return { httpStatus: 202, body: { invited: true, activated: false, status: 'invited', user_id: authUserId, error: 'The invitation is recorded. Staff access will begin after email confirmation and password setup.' } }
    }
    return { httpStatus: 503, body: { invited: false, activated: false, status: recorded?.status || 'unknown', error: 'The invitation state could not be verified. Refresh Staff Management before retrying.' } }
  }
}

async function readInvitation(lookup, invitationId) {
  if (typeof lookup !== 'function') return null
  try {
    const result = valueOf(await lookup({ invitationId }))
    const record = typeof result === 'string' ? JSON.parse(result) : result
    return record && typeof record === 'object' ? record : null
  } catch {
    return null
  }
}
