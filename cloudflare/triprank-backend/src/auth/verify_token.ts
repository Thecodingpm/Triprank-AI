import { AuthUser } from '../types';

interface JwkKey {
  kty: string;
  alg: string;
  use: string;
  kid: string;
  n: string;
  e: string;
}

interface JwksResponse {
  keys: JwkKey[];
}

let cachedJwks: { keys: Map<string, JwkKey>; expiresAt: number } | null = null;

function base64UrlToUint8Array(base64Url: string): Uint8Array {
  const base64 = base64Url.replace(/-/g, '+').replace(/_/g, '/');
  const padLen = (4 - (base64.length % 4)) % 4;
  const padded = base64 + '='.repeat(padLen);
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function base64UrlDecodeJson<T = any>(base64Url: string): T {
  const base64 = base64Url.replace(/-/g, '+').replace(/_/g, '/');
  const padLen = (4 - (base64.length % 4)) % 4;
  const padded = base64 + '='.repeat(padLen);
  const jsonStr = decodeURIComponent(
    atob(padded)
      .split('')
      .map((c) => '%' + ('00' + c.charCodeAt(0).toString(16)).slice(-2))
      .join('')
  );
  return JSON.parse(jsonStr);
}

export async function fetchGoogleJwks(forceRefresh = false): Promise<Map<string, JwkKey>> {
  const now = Date.now();
  if (!forceRefresh && cachedJwks && cachedJwks.expiresAt > now) {
    return cachedJwks.keys;
  }

  const url = 'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
  const response = await fetch(url, {
    headers: { 'User-Agent': 'TripRank-Backend-Worker' },
  });

  if (!response.ok) {
    throw new Error(`Failed to fetch Google JWKS: ${response.status}`);
  }

  // Parse cache-control max-age
  const cacheControl = response.headers.get('cache-control') || '';
  const maxAgeMatch = cacheControl.match(/max-age=(\d+)/);
  const maxAgeSeconds = maxAgeMatch ? parseInt(maxAgeMatch[1], 10) : 3600;
  const expiresAt = now + maxAgeSeconds * 1000;

  const data = (await response.json()) as JwksResponse;
  const keyMap = new Map<string, JwkKey>();
  for (const key of data.keys) {
    keyMap.set(key.kid, key);
  }

  cachedJwks = { keys: keyMap, expiresAt };
  return keyMap;
}

// Allow injecting custom key resolver for unit testing
export type JwkResolver = (kid: string) => Promise<JwkKey | null>;

let customJwkResolver: JwkResolver | null = null;

export function setCustomJwkResolverForTesting(resolver: JwkResolver | null) {
  customJwkResolver = resolver;
}

export async function verifyFirebaseIdToken(
  token: string,
  expectedProjectId: string,
  nowSeconds = Math.floor(Date.now() / 1000)
): Promise<AuthUser> {
  if (!token || typeof token !== 'string') {
    throw new Error('Missing token');
  }

  const parts = token.trim().split('.');
  if (parts.length !== 3) {
    throw new Error('Malformed token: must have 3 segments');
  }

  const [headerB64, payloadB64, signatureB64] = parts;

  let header: { alg?: string; kid?: string; typ?: string };
  let payload: Record<string, any>;

  try {
    header = base64UrlDecodeJson(headerB64);
    payload = base64UrlDecodeJson(payloadB64);
  } catch {
    throw new Error('Malformed token: invalid Base64 or JSON');
  }

  if (header.alg !== 'RS256') {
    throw new Error(`Unsupported token algorithm: ${header.alg}`);
  }

  if (!header.kid) {
    throw new Error('Token header missing "kid"');
  }

  let jwk: JwkKey | null = null;
  if (customJwkResolver) {
    jwk = await customJwkResolver(header.kid);
  } else {
    let keys = await fetchGoogleJwks();
    jwk = keys.get(header.kid) || null;
    if (!jwk) {
      // Retry with force refresh once in case key was just rotated
      keys = await fetchGoogleJwks(true);
      jwk = keys.get(header.kid) || null;
    }
  }

  if (!jwk) {
    throw new Error(`Public key with kid "${header.kid}" not found`);
  }

  // Import public key into Web Crypto
  const cryptoKey = await crypto.subtle.importKey(
    'jwk',
    {
      kty: jwk.kty,
      alg: 'RS256',
      n: jwk.n,
      e: jwk.e,
      ext: true,
    },
    {
      name: 'RSASSA-PKCS1-v1_5',
      hash: { name: 'SHA-256' },
    },
    false,
    ['verify']
  );

  // Verify signature
  const dataToVerify = new TextEncoder().encode(`${headerB64}.${payloadB64}`);
  const signatureBytes = base64UrlToUint8Array(signatureB64);

  const isValid = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    signatureBytes,
    dataToVerify
  );

  if (!isValid) {
    throw new Error('Invalid token signature');
  }

  // Validate payload claims
  const expectedIssuer = `https://securetoken.google.com/${expectedProjectId}`;
  if (payload.iss !== expectedIssuer) {
    throw new Error(`Token issuer mismatch: expected ${expectedIssuer}, got ${payload.iss}`);
  }

  if (payload.aud !== expectedProjectId) {
    throw new Error(`Token audience mismatch: expected ${expectedProjectId}, got ${payload.aud}`);
  }

  if (typeof payload.sub !== 'string' || !payload.sub.trim()) {
    throw new Error('Token "sub" (UID) claim is empty or invalid');
  }

  if (typeof payload.exp !== 'number' || payload.exp <= nowSeconds) {
    throw new Error('Token has expired');
  }

  if (typeof payload.iat !== 'number' || payload.iat > nowSeconds + 300) {
    throw new Error('Token issued in the future');
  }

  if (typeof payload.auth_time === 'number' && payload.auth_time > nowSeconds + 300) {
    throw new Error('Token auth_time is in the future');
  }

  return {
    uid: payload.sub,
    email: typeof payload.email === 'string' ? payload.email : undefined,
    claims: payload,
  };
}
