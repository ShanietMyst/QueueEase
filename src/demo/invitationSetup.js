export function requiresStaffInvitationPasswordSetup(authUser, profile) {
  return typeof authUser?.user_metadata?.queueease_staff_invitation_id === 'string'
    && (!profile || !profile.is_active)
}
