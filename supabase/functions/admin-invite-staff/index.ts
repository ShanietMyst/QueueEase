import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.119.0'
import { getCorsHeaders, isAllowedCorsPreflight } from '../_shared/cors.js'
import { provisionStagedStaffInvitation } from '../_shared/staffInvitationWorkflow.js'

const STAFF_INVITATION_REDIRECT_URL = 'https://shanietmyst.github.io/QueueEase/'

function json(body: Record<string, unknown>, status: number, cors: Record<string, string>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  })
}

function invitationIdFromBody(body: unknown) {
  if (typeof body !== 'object' || body === null) return null
  const { invitationId } = body as Record<string, unknown>
  return typeof invitationId === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(invitationId)
    ? invitationId
    : null
}

Deno.serve(async (request: Request) => {
  const origin = request.headers.get('Origin') || ''
  const cors = getCorsHeaders(origin, Deno.env.get('QUEUEEASE_ALLOWED_ORIGINS') || '')
  if (!cors) return new Response(null, { status: 403 })

  if (request.method === 'OPTIONS') {
    const method = request.headers.get('Access-Control-Request-Method')
    const headers = request.headers.get('Access-Control-Request-Headers') || ''
    if (!isAllowedCorsPreflight(method, headers)) return json({ error: 'Request not allowed.' }, 400, cors)
    return new Response(null, { status: 204, headers: cors })
  }
  if (request.method !== 'POST') return json({ error: 'Request not allowed.' }, 405, cors)

  try {
    const authorization = request.headers.get('Authorization')
    const url = Deno.env.get('SUPABASE_URL')
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY') || Deno.env.get('SUPABASE_PUBLISHABLE_KEY')
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    if (!authorization || !url || !anonKey || !serviceRoleKey) return json({ error: 'Staff invitation is unavailable.' }, 503, cors)

    const bodyText = await request.text()
    if (bodyText.length > 1024) return json({ error: 'Invalid staff invitation request.' }, 400, cors)
    let body: unknown
    try { body = JSON.parse(bodyText) } catch { return json({ error: 'Invalid staff invitation request.' }, 400, cors) }
    const invitationId = invitationIdFromBody(body)
    if (!invitationId) return json({ error: 'A valid staff invitation request is required.' }, 400, cors)

    const caller = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    })
    const bearerToken = authorization.replace(/^Bearer\s+/i, '')
    if (!bearerToken || bearerToken.length > 8192) return json({ error: 'An administrator session is required.' }, 401, cors)
    const { data: authData, error: authError } = await caller.auth.getUser(bearerToken)
    if (authError || !authData.user) return json({ error: 'An administrator session is required.' }, 401, cors)

    const { data: profile, error: profileError } = await caller.from('users')
      .select('id,role,is_active').eq('id', authData.user.id).maybeSingle()
    if (profileError) throw profileError
    const { data: adminRecord, error: adminError } = await caller.from('administrators')
      .select('id').eq('id', authData.user.id).eq('is_active', true).maybeSingle()
    if (adminError) throw adminError
    if (!profile || profile.role !== 'admin' || !profile.is_active || !adminRecord) {
      return json({ error: 'Administrator access is required.' }, 403, cors)
    }

    const { data: rawInvitation, error: requestError } = await caller.rpc('admin_staff_invitation_details', {
      p_invitation_id: invitationId,
    })
    if (requestError) throw requestError
    const invitation = typeof rawInvitation === 'string' ? JSON.parse(rawInvitation) : rawInvitation
    if (!invitation || !['pending', 'sending', 'invited', 'activated'].includes(invitation.status)) {
      return json({ error: 'This staff invitation is no longer available.' }, 409, cors)
    }

    const service = createClient(url, serviceRoleKey, { auth: { persistSession: false, autoRefreshToken: false } })
    const outcome = await provisionStagedStaffInvitation({
      invitation,
      adminId: authData.user.id,
      claim: ({ invitationId, adminId }) => service.rpc('admin_claim_staff_invitation', {
        p_invitation_id: invitationId, p_admin_id: adminId,
      }),
      invite: async (staged) => {
        const { data, error } = await service.auth.admin.inviteUserByEmail(staged.email, {
          data: {
            full_name: staged.full_name,
            contact_number: staged.contact_number,
            queueease_staff_invitation_id: staged.invitation_id,
            queueease_staff_claim_token: staged.claim_token,
          },
          redirectTo: STAFF_INVITATION_REDIRECT_URL,
        })
        if (error || !data?.user) return { error: error || new Error('Auth did not return a user.') }
        return { user: data.user }
      },
      release: ({ invitationId, claimToken, adminId }) => service.rpc('admin_release_staff_invitation_claim', {
        p_invitation_id: invitationId, p_claim_token: claimToken, p_admin_id: adminId,
      }),
      activate: ({ invitationId: id, authUserId, adminId }) => service.rpc('admin_process_staff_invitation', {
        p_invitation_id: id, p_auth_user_id: authUserId, p_admin_id: adminId,
      }),
      lookup: ({ invitationId }) => caller.rpc('admin_staff_invitation_details', {
        p_invitation_id: invitationId,
      }),
    })
    return json(outcome.body, outcome.httpStatus, cors)
  } catch (error) {
    console.error('admin-invite-staff failed', error)
    return json({ error: 'Staff invitation could not be completed. Check Staff Management and retry if the request is still pending.' }, 500, cors)
  }
})
