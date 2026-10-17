const cachedTokens = new Map<
  string,
  { accessToken: string; expiresAt: number }
>();

export function cleanPrivateKeyPem(raw: string): string {
  let cleaned = raw.trim();
  // Strip surrounding quotes if present
  if (
    (cleaned.startsWith('"') && cleaned.endsWith('"')) ||
    (cleaned.startsWith("'") && cleaned.endsWith("'"))
  ) {
    cleaned = cleaned.slice(1, -1);
  }
  // Replace literal escaped newlines/returns with actual whitespace
  cleaned = cleaned.replace(/\\n/g, '\n').replace(/\\r/g, '\r');
  return cleaned;
}

export function pemToBinary(rawPem: string): ArrayBuffer {
  if (!rawPem || typeof rawPem !== 'string' || !rawPem.trim()) {
    throw new Error('PRIVATE_KEY_EMPTY');
  }

  const pem = cleanPrivateKeyPem(rawPem);
  const cleanPem = pem
    .replace(/-----BEGIN[ A-Z0-9_-]+-----/g, '')
    .replace(/-----END[ A-Z0-9_-]+-----/g, '')
    .replace(/\s+/g, '');

  if (!cleanPem) {
    throw new Error('PRIVATE_KEY_EMPTY');
  }

  try {
    const binary = atob(cleanPem);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) {
      bytes[i] = binary.charCodeAt(i);
    }
    return bytes.buffer;
  } catch (err: any) {
    throw new Error(`PRIVATE_KEY_BASE64_DECODE_FAILED: ${err.message || 'invalid base64'}`);
  }
}

function base64UrlEncode(data: string | Uint8Array): string {
  let base64: string;
  if (typeof data === 'string') {
    base64 = btoa(unescape(encodeURIComponent(data)));
  } else {
    let binary = '';
    for (let i = 0; i < data.length; i++) {
      binary += String.fromCharCode(data[i]);
    }
    base64 = btoa(binary);
  }
  return base64.replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export async function getGoogleOAuthAccessToken(
  clientEmail: string,
  privateKeyPem: string,
  scopes: string[] = [
    'https://www.googleapis.com/auth/datastore',
    'https://www.googleapis.com/auth/firebase.messaging',
  ]
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const scopeKey = [...scopes].sort().join(' ');
  const cachedToken = cachedTokens.get(scopeKey);
  // Re-use cached token if valid for at least 5 more minutes
  if (cachedToken && cachedToken.expiresAt > now + 300) {
    return cachedToken.accessToken;
  }

  console.log('[DIAGNOSTIC][OAUTH] Starting Google service account authentication...');

  let derBuffer: ArrayBuffer;
  try {
    derBuffer = pemToBinary(privateKeyPem);
  } catch (err: any) {
    console.error('[DIAGNOSTIC][OAUTH] PRIVATE_KEY_PARSE_FAILED', {
      error: err.message || 'unknown error',
    });
    throw new Error('PRIVATE_KEY_IMPORT_FAILED');
  }

  let privateKey: CryptoKey;
  try {
    privateKey = await crypto.subtle.importKey(
      'pkcs8',
      derBuffer,
      { name: 'RSASSA-PKCS1-v1_5', hash: { name: 'SHA-256' } },
      false,
      ['sign']
    );
    console.log('[DIAGNOSTIC][OAUTH] Private key imported successfully by Web Crypto.');
  } catch (err: any) {
    console.error('[DIAGNOSTIC][OAUTH] PRIVATE_KEY_IMPORT_FAILED', {
      errorType: err.name,
      message: err.message,
    });
    throw new Error('PRIVATE_KEY_IMPORT_FAILED');
  }

  const header = { alg: 'RS256', typ: 'JWT' };
  const payload = {
    iss: clientEmail,
    sub: clientEmail,
    aud: 'https://oauth2.googleapis.com/token',
    scope: scopes.join(' '),
    iat: now,
    exp: now + 3600,
  };

  const headerB64 = base64UrlEncode(JSON.stringify(header));
  const payloadB64 = base64UrlEncode(JSON.stringify(payload));
  const dataToSign = new TextEncoder().encode(`${headerB64}.${payloadB64}`);

  const signatureBytes = new Uint8Array(
    await crypto.subtle.sign('RSASSA-PKCS1-v1_5', privateKey, dataToSign)
  );
  const signatureB64 = base64UrlEncode(signatureBytes);
  const jwt = `${headerB64}.${payloadB64}.${signatureB64}`;

  const params = new URLSearchParams();
  params.set('grant_type', 'urn:ietf:params:oauth:grant-type:jwt-bearer');
  params.set('assertion', jwt);

  console.log('[DIAGNOSTIC][OAUTH] Exchanging signed assertion with Google OAuth2 token endpoint...');
  let response: Response;
  try {
    response = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
    });
  } catch (netErr: any) {
    console.error('[DIAGNOSTIC][OAUTH] GOOGLE_OAUTH_NETWORK_FAILED', {
      message: netErr.message,
    });
    throw new Error('GOOGLE_OAUTH_FAILED');
  }

  if (!response.ok) {
    const errorText = await response.text();
    let detail = errorText;
    try {
      const parsed = JSON.parse(errorText);
      detail = parsed.error_description || parsed.error || errorText;
    } catch {}
    console.error('[DIAGNOSTIC][OAUTH] GOOGLE_OAUTH_FAILED', {
      status: response.status,
      detail: detail.slice(0, 200),
    });
    throw new Error(`GOOGLE_OAUTH_FAILED (${response.status})`);
  }

  const tokenData = (await response.json()) as { access_token: string; expires_in: number };
  cachedTokens.set(scopeKey, {
    accessToken: tokenData.access_token,
    expiresAt: now + (tokenData.expires_in || 3600),
  });

  console.log('[DIAGNOSTIC][OAUTH] Google access token obtained and cached successfully.');
  return tokenData.access_token;
}
