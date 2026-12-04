const DEFAULT_ALLOWED_ORIGINS = [
  'http://localhost:5173',
  'https://shanietmyst.github.io',
]

const ALLOWED_REQUEST_HEADERS = [
  'authorization',
  'apikey',
  'content-type',
  'x-client-info',
  'x-supabase-api-version',
  'x-retry-count',
  'traceparent',
  'tracestate',
  'baggage',
]

export function getCorsHeaders(origin, additionalAllowedOrigins = '') {
  const allowedOrigins = new Set([
    ...DEFAULT_ALLOWED_ORIGINS,
    ...additionalAllowedOrigins.split(',').map((value) => value.trim()).filter(Boolean),
  ])
  if (!origin || !allowedOrigins.has(origin)) return null

  return {
    'Access-Control-Allow-Origin': origin,
    'Access-Control-Allow-Headers': ALLOWED_REQUEST_HEADERS.join(', '),
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Access-Control-Max-Age': '86400',
    'Vary': 'Origin',
  }
}

export function isAllowedCorsPreflight(requestedMethod, requestedHeaders = '') {
  if (requestedMethod && requestedMethod.trim().toUpperCase() !== 'POST') return false
  const allowedHeaders = new Set(ALLOWED_REQUEST_HEADERS)
  return requestedHeaders
    .split(',')
    .map((header) => header.trim().toLowerCase())
    .filter(Boolean)
    .every((header) => allowedHeaders.has(header))
}
