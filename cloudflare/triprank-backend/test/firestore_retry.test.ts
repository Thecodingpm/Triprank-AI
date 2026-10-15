import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  FirestoreClient,
  FirestoreTransactionContentionError,
} from '../src/firebase/firestore';

const abortedBody = JSON.stringify({
  error: {
    code: 409,
    message: 'Too much contention on these documents. Please try again.',
    status: 'ABORTED',
  },
});

test('Firestore transaction ABORTED retries the complete transaction with a fresh ID', async () => {
  let beginCount = 0;
  let commitCount = 0;
  let callbackCount = 0;
  const transactionIds: string[] = [];
  const delays: number[] = [];

  const client = new FirestoreClient(
    { projectId: 'triprank-46696' },
    {
      authHeaderProvider: async () => 'Bearer test',
      random: () => 0,
      sleep: async (milliseconds) => {
        delays.push(milliseconds);
      },
      fetcher: async (input, init) => {
        const url = String(input);
        if (url.endsWith(':beginTransaction')) {
          beginCount += 1;
          return Response.json({ transaction: `tx-${beginCount}` });
        }
        if (url.endsWith(':commit')) {
          commitCount += 1;
          const body = JSON.parse(String(init?.body));
          transactionIds.push(body.transaction);
          if (commitCount === 1) {
            return new Response(abortedBody, { status: 409 });
          }
          return Response.json({ writeResults: [] });
        }
        if (url.endsWith(':rollback')) {
          return Response.json({});
        }
        throw new Error(`Unexpected URL: ${url}`);
      },
    }
  );

  const result = await client.runTransaction(async (tx) => {
    callbackCount += 1;
    tx.set('driveTogetherSessions/session-1', { status: 'active' });
    return `attempt-${callbackCount}`;
  });

  assert.equal(result, 'attempt-2');
  assert.equal(callbackCount, 2);
  assert.deepEqual(transactionIds, ['tx-1', 'tx-2']);
  assert.deepEqual(delays, [80]);
});

test('repeated Firestore ABORTED stops at the configured bound with a safe error', async () => {
  let beginCount = 0;
  let callbackCount = 0;
  const delays: number[] = [];

  const client = new FirestoreClient(
    { projectId: 'triprank-46696' },
    {
      authHeaderProvider: async () => 'Bearer test',
      maxTransactionAttempts: 3,
      random: () => 0,
      sleep: async (milliseconds) => {
        delays.push(milliseconds);
      },
      fetcher: async (input) => {
        const url = String(input);
        if (url.endsWith(':beginTransaction')) {
          beginCount += 1;
          return Response.json({ transaction: `tx-${beginCount}` });
        }
        if (url.endsWith(':commit')) {
          return new Response(abortedBody, { status: 409 });
        }
        if (url.endsWith(':rollback')) return Response.json({});
        throw new Error(`Unexpected URL: ${url}`);
      },
    }
  );

  await assert.rejects(
    () =>
      client.runTransaction(async (tx) => {
        callbackCount += 1;
        tx.update('driveTogetherSessions/session-1', { status: 'cancelled' });
      }),
    (error: unknown) => {
      assert.ok(error instanceof FirestoreTransactionContentionError);
      assert.equal(error.attempts, 3);
      assert.equal(
        error.message,
        'Drive Together is busy updating. Please try again.'
      );
      assert.ok(!error.message.includes('Firestore transaction commit failed'));
      assert.ok(!error.message.includes('{"error"'));
      return true;
    }
  );

  assert.equal(callbackCount, 3);
  assert.deepEqual(delays, [80, 160]);
});
