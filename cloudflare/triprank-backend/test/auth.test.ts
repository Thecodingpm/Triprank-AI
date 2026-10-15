import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  verifyFirebaseIdToken,
  setCustomJwkResolverForTesting,
} from '../src/auth/verify_token';

// Helper to base64url encode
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

interface TestKeyContext {
  keyPair: CryptoKeyPair;
  jwk: any;
  kid: string;
}

async function generateTestRsaKey(kid = 'test-key-1'): Promise<TestKeyContext> {
  const keyPair = await crypto.subtle.generateKey(
    {
      name: 'RSASSA-PKCS1-v1_5',
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: { name: 'SHA-256' },
    },
    true,
    ['sign', 'verify']
  );

  const exportedPublic = (await crypto.subtle.exportKey('jwk', keyPair.publicKey)) as any;
  exportedPublic.kid = kid;
  exportedPublic.alg = 'RS256';
  exportedPublic.use = 'sig';

  return { keyPair, jwk: exportedPublic, kid };
}

async function createSignedToken(
  ctx: TestKeyContext,
  payload: Record<string, any>,
  headerOverrides: Record<string, any> = {}
): Promise<string> {
  const header = {
    alg: 'RS256',
    kid: ctx.kid,
    typ: 'JWT',
    ...headerOverrides,
  };

  const headerB64 = base64UrlEncode(JSON.stringify(header));
  const payloadB64 = base64UrlEncode(JSON.stringify(payload));
  const dataToSign = new TextEncoder().encode(`${headerB64}.${payloadB64}`);

  const signature = new Uint8Array(
    await crypto.subtle.sign('RSASSA-PKCS1-v1_5', ctx.keyPair.privateKey, dataToSign)
  );
  const signatureB64 = base64UrlEncode(signature);

  return `${headerB64}.${payloadB64}.${signatureB64}`;
}

test('Auth: valid Firebase token cryptographically verifies', async () => {
  const ctx = await generateTestRsaKey('valid-key');
  setCustomJwkResolverForTesting(async (kid) => (kid === ctx.kid ? ctx.jwk : null));

  const now = Math.floor(Date.now() / 1000);
  const token = await createSignedToken(ctx, {
    sub: 'user-ahmad-123',
    email: 'ahmad@example.com',
    iss: 'https://securetoken.google.com/triprank-46696',
    aud: 'triprank-46696',
    iat: now - 60,
    exp: now + 3600,
    auth_time: now - 60,
  });

  const verified = await verifyFirebaseIdToken(token, 'triprank-46696', now);
  assert.equal(verified.uid, 'user-ahmad-123');
  assert.equal(verified.email, 'ahmad@example.com');
  assert.equal(verified.claims.sub, 'user-ahmad-123');
});

test('Auth: missing or empty token throws', async () => {
  await assert.rejects(() => verifyFirebaseIdToken('', 'triprank-46696'), /Missing token/);
  await assert.rejects(() => (verifyFirebaseIdToken as any)(null, 'triprank-46696'), /Missing token/);
});

test('Auth: malformed token throws', async () => {
  await assert.rejects(
    () => verifyFirebaseIdToken('not-a-jwt', 'triprank-46696'),
    /Malformed token/
  );
  await assert.rejects(
    () => verifyFirebaseIdToken('only.twosegments', 'triprank-46696'),
    /Malformed token/
  );
});

test('Auth: expired token is rejected', async () => {
  const ctx = await generateTestRsaKey('expired-key');
  setCustomJwkResolverForTesting(async (kid) => (kid === ctx.kid ? ctx.jwk : null));

  const now = Math.floor(Date.now() / 1000);
  const token = await createSignedToken(ctx, {
    sub: 'user-expired',
    iss: 'https://securetoken.google.com/triprank-46696',
    aud: 'triprank-46696',
    iat: now - 3600,
    exp: now - 60, // Expired 1 min ago
    auth_time: now - 3600,
  });

  await assert.rejects(
    () => verifyFirebaseIdToken(token, 'triprank-46696', now),
    /Token has expired/
  );
});

test('Auth: wrong Firebase project / audience is rejected', async () => {
  const ctx = await generateTestRsaKey('wrong-aud-key');
  setCustomJwkResolverForTesting(async (kid) => (kid === ctx.kid ? ctx.jwk : null));

  const now = Math.floor(Date.now() / 1000);
  const token = await createSignedToken(ctx, {
    sub: 'user-wrong-aud',
    iss: 'https://securetoken.google.com/triprank-46696',
    aud: 'other-firebase-project',
    iat: now - 60,
    exp: now + 3600,
  });

  await assert.rejects(
    () => verifyFirebaseIdToken(token, 'triprank-46696', now),
    /Token audience mismatch/
  );
});

test('Auth: forged or altered signature is rejected', async () => {
  const ctx1 = await generateTestRsaKey('key-1');
  const ctx2 = await generateTestRsaKey('key-2');
  // Resolver returns key-1's public key, but token is signed by key-2
  setCustomJwkResolverForTesting(async (kid) => (kid === ctx1.kid ? ctx1.jwk : null));

  const now = Math.floor(Date.now() / 1000);
  const token = await createSignedToken(
    ctx2,
    {
      sub: 'hacker-uid',
      iss: 'https://securetoken.google.com/triprank-46696',
      aud: 'triprank-46696',
      iat: now - 60,
      exp: now + 3600,
    },
    { kid: ctx1.kid }
  );

  await assert.rejects(
    () => verifyFirebaseIdToken(token, 'triprank-46696', now),
    /Invalid token signature/
  );
});

test('Auth: forged token payload tampering is rejected', async () => {
  const ctx = await generateTestRsaKey('tamper-key');
  setCustomJwkResolverForTesting(async (kid) => (kid === ctx.kid ? ctx.jwk : null));

  const now = Math.floor(Date.now() / 1000);
  const token = await createSignedToken(ctx, {
    sub: 'legit-user',
    iss: 'https://securetoken.google.com/triprank-46696',
    aud: 'triprank-46696',
    iat: now - 60,
    exp: now + 3600,
  });

  const [headerB64, , sigB64] = token.split('.');
  // Tamper with payload by replacing with different user
  const forgedPayload = base64UrlEncode(
    JSON.stringify({
      sub: 'impersonated-user',
      iss: 'https://securetoken.google.com/triprank-46696',
      aud: 'triprank-46696',
      iat: now - 60,
      exp: now + 3600,
    })
  );

  const tamperedToken = `${headerB64}.${forgedPayload}.${sigB64}`;

  await assert.rejects(
    () => verifyFirebaseIdToken(tamperedToken, 'triprank-46696', now),
    /Invalid token signature/
  );
});
