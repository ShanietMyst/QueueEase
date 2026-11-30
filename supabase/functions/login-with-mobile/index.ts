// DEFERRED: the active frontend uses email/password authentication only.
// Do not deploy until a shared rate-limit backend is configured and the
// review-only database prerequisites have been separately approved/applied.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.119.0'
import { getCorsHeaders, isAllowedCorsPreflight } from '../_shared/cors.js'
import { normalizePhilippineMobile } from '../_shared/normalizePhilippineMobile.js'

const INVALID_CREDENTIALS = 'Email/mobile number or password is incorrect.'
const UNAVAILABLE = 'Mobile sign-in is temporarily unavailable.'

class RateLimiterUnavailable extends Error {}

function jsonResponse(body: unknown, status: number, corsHeaders: Record<string, string>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      'Content-Type': 'application/json',
    },
  })
}

async function hmacHex(secret: string, value: string) {
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  )
  const signature = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(value))
  return Array.from(new Uint8Array(signature), (byte) => byte.toString(16).padStart(2, '0')).join('')
}

async function consumeRateLimit(normalizedMobile: string) {
  // This endpoint must atomically consume a shared, persistent phone bucket and
  // return { allowed: boolean }; missing or unhealthy limiter config fails closed.
  const endpoint = Deno.env.get('QUEUEEASE_PHONE_RATE_LIMIT_URL')
  const serviceSecret = Deno.env.get('QUEUEEASE_PHONE_RATE_LIMIT_SECRET')
  const hashSecret = Deno.env.get('QUEUEEASE_PHONE_RATE_LIMIT_HMAC_KEY')
  if (!endpoint || !serviceSecret || serviceSecret.length < 32 || !hashSecret || hashSecret.length < 32) {
    throw new RateLimiterUnavailable()
  }
  const endpointUrl = new URL(endpoint)
  if (endpointUrl.protocol !== 'https:' || endpointUrl.username || endpointUrl.password) {
    throw new RateLimiterUnavailable()
  }

  const subjectHash = await hmacHex(hashSecret, normalizedMobile)
  const controller = new AbortController()
  const timeout = setTimeout(() => controller.abort(), 3000)
  try {
    const response = await fetch(endpointUrl, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${serviceSecret}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ scope: 'queueease-mobile-login', subject_hash: subjectHash }),
      redirect: 'error',
      signal: controller.signal,
    })
    if (!response.ok) throw new RateLimiterUnavailable()

    const decision: unknown = await response.json()
    if (typeof decision !== 'object' || decision === null || !('allowed' in decision) || typeof decision.allowed !== 'boolean') {
      throw new RateLimiterUnavailable()
    }
    return decision.allowed
  } finally {
    clearTimeout(timeout)
  }
}

Deno.serve(async (request: Request) => {
  const origin = request.headers.get('Origin') || ''
  const corsHeaders = getCorsHeaders(origin, Deno.env.get('QUEUEEASE_ALLOWED_ORIGINS') || '')
  if (!corsHeaders) return new Response(null, { status: 403 })

  if (request.method === 'OPTIONS') {
    const requestedMethod = request.headers.get('Access-Control-Request-Method')
    const requestedHeaders = request.headers.get('Access-Control-Request-Headers') || ''
    if (requestedMethod && requestedMethod.trim().toUpperCase() !== 'POST') {
      return jsonResponse({ error: UNAVAILABLE }, 405, corsHeaders)
    }
    if (!isAllowedCorsPreflight(requestedMethod, requestedHeaders)) {
      return jsonResponse({ error: UNAVAILABLE }, 400, corsHeaders)
    }
    return new Response(null, { status: 204, headers: corsHeaders })
  }
  if (request.method !== 'POST') return jsonResponse({ error: UNAVAILABLE }, 405, corsHeaders)

  try {
    const rawBody = await request.text()
    if (rawBody.length > 2048) return jsonResponse({ error: INVALID_CREDENTIALS }, 401, corsHeaders)

    let body: unknown
    try {
      body = JSON.parse(rawBody)
    } catch {
      return jsonResponse({ error: INVALID_CREDENTIALS }, 401, corsHeaders)
    }
    if (typeof body !== 'object' || body === null || !('mobile' in body) || !('password' in body)) {
      return jsonResponse({ error: INVALID_CREDENTIALS }, 401, corsHeaders)
    }

    const mobile = typeof body.mobile === 'string' ? body.mobile : ''
    const password = typeof body.password === 'string' ? body.password : ''
    const normalizedMobile = normalizePhilippineMobile(mobile)
    if (!normalizedMobile || !password || password.length > 72) {
      return jsonResponse({ error: INVALID_CREDENTIALS }, 401, corsHeaders)
    }

    if (!(await consumeRateLimit(normalizedMobile))) {
      return jsonResponse({ error: 'Sign-in is temporarily unavailable. Please try again later.' }, 429, corsHeaders)
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    const publicKey = Deno.env.get('SUPABASE_ANON_KEY') || Deno.env.get('SUPABASE_PUBLISHABLE_KEY')
    if (!supabaseUrl || !serviceRoleKey || !publicKey) throw new RateLimiterUnavailable()

    const profileClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
    })
    const { data: profiles, error: profileError } = await profileClient
      .from('users')
      .select('email')
      .eq('contact_number_normalized', normalizedMobile)
      .eq('is_active', true)
      .limit(2)
    if (profileError) throw new RateLimiterUnavailable()
    if (!profiles || profiles.length !== 1 || !profiles[0].email) {
      return jsonResponse({ error: INVALID_CREDENTIALS }, 401, corsHeaders)
    }

    const authClient = createClient(supabaseUrl, publicKey, {
      auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
    })
    const { data, error: authError } = await authClient.auth.signInWithPassword({
      email: profiles[0].email,
      password,
    })
    if (authError || !data.session) {
      return jsonResponse({ error: INVALID_CREDENTIALS }, 401, corsHeaders)
    }

    return jsonResponse({
      access_token: data.session.access_token,
      refresh_token: data.session.refresh_token,
    }, 200, corsHeaders)
  } catch (error) {
    if (error instanceof RateLimiterUnavailable) {
      return jsonResponse({ error: UNAVAILABLE }, 503, corsHeaders)
    }
    return jsonResponse({ error: UNAVAILABLE }, 503, corsHeaders)
  }
})
