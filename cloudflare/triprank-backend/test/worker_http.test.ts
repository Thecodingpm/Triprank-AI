import { test } from 'node:test';
import assert from 'node:assert/strict';
import worker from '../src/index';
import { Env } from '../src/types';

const testEnv: Env = {
  FIREBASE_PROJECT_ID: 'triprank-46696',
};

test('Worker HTTP: GET / returns health check', async () => {
  const req = new Request('https://triprank-backend.ahmadmuaaz292.workers.dev/', {
    method: 'GET',
  });
  const res = await worker.fetch(req, testEnv);
  assert.equal(res.status, 200);
  const data = (await res.json()) as any;
  assert.equal(data.ok, true);
  assert.equal(data.service, 'triprank-backend');
});

test('Worker HTTP: OPTIONS /drive-together returns 204 CORS', async () => {
  const req = new Request('https://triprank-backend.ahmadmuaaz292.workers.dev/drive-together', {
    method: 'OPTIONS',
  });
  const res = await worker.fetch(req, testEnv);
  assert.equal(res.status, 204);
  assert.equal(res.headers.get('Access-Control-Allow-Origin'), '*');
});

test('Worker HTTP: unknown route returns 404', async () => {
  const req = new Request('https://triprank-backend.ahmadmuaaz292.workers.dev/unknown', {
    method: 'GET',
  });
  const res = await worker.fetch(req, testEnv);
  assert.equal(res.status, 404);
  const body = (await res.json()) as any;
  assert.equal(body.error.status, 'NOT_FOUND');
});

test('Worker HTTP: missing Authorization returns 401', async () => {
  const req = new Request('https://triprank-backend.ahmadmuaaz292.workers.dev/drive-together', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ data: { action: 'create' } }),
  });
  const res = await worker.fetch(req, testEnv);
  assert.equal(res.status, 401);
  const body = (await res.json()) as any;
  assert.equal(body.error.message, 'Sign in first.');
  assert.equal(body.error.status, 'UNAUTHENTICATED');
});

test('Worker HTTP: malformed Bearer token returns 401', async () => {
  const req = new Request('https://triprank-backend.ahmadmuaaz292.workers.dev/drive-together', {
    method: 'POST',
    headers: {
      Authorization: 'Bearer invalid-token-string',
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ data: { action: 'create' } }),
  });
  const res = await worker.fetch(req, testEnv);
  assert.equal(res.status, 401);
  const body = (await res.json()) as any;
  assert.equal(body.error.status, 'UNAUTHENTICATED');
});

test('Worker HTTP: oversized payload (>64KB) returns 413', async () => {
  const hugeString = 'a'.repeat(70 * 1024);
  const req = new Request('https://triprank-backend.ahmadmuaaz292.workers.dev/drive-together', {
    method: 'POST',
    headers: {
      Authorization: 'Bearer dummy-token',
      'Content-Type': 'application/json',
      'Content-Length': String(hugeString.length),
    },
    body: hugeString,
  });
  const res = await worker.fetch(req, testEnv);
  assert.equal(res.status, 413);
  const body = (await res.json()) as any;
  assert.equal(body.error.status, 'PAYLOAD_TOO_LARGE');
});
