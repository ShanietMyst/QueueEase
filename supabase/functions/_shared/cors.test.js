import { describe, expect, it } from 'vitest'
import { getCorsHeaders, isAllowedCorsPreflight } from './cors.js'

describe('mobile login CORS policy', () => {
  it.each(['http://localhost:5173', 'https://shanietmyst.github.io'])(
    'allows the QueueEase origin %s with explicit CORS headers',
    (origin) => {
      expect(getCorsHeaders(origin)).toEqual({
        'Access-Control-Allow-Origin': origin,
        'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info, x-supabase-api-version, x-retry-count, traceparent, tracestate, baggage',
        'Access-Control-Allow-Methods': 'POST, OPTIONS',
        'Access-Control-Max-Age': '86400',
        'Vary': 'Origin',
      })
    },
  )

  it('allows explicitly configured origins without allowing arbitrary sites', () => {
    expect(getCorsHeaders('https://staging.queueease.example', 'https://staging.queueease.example'))
      .toHaveProperty('Access-Control-Allow-Origin', 'https://staging.queueease.example')
    expect(getCorsHeaders('https://untrusted.example')).toBeNull()
  })

  it('allows POST preflights with Supabase client headers', () => {
    expect(isAllowedCorsPreflight(
      'POST',
      'authorization, apikey, content-type, x-client-info, traceparent',
    )).toBe(true)
  })

  it('rejects unsupported methods and request headers', () => {
    expect(isAllowedCorsPreflight('GET', 'authorization')).toBe(false)
    expect(isAllowedCorsPreflight('POST', 'authorization, x-untrusted-header')).toBe(false)
  })
})
