import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  AccountDeletionDependencies,
  deleteVerifiedAccount,
} from '../src/account/account_deletion_service';

function harness(options: { storageFails?: boolean } = {}) {
  const events: string[] = [];
  const deleted: string[] = [];
  const patched: Array<{ path: string; data: Record<string, unknown> }> = [];
  const firestore = {
    async getDoc(path: string) {
      if (path === 'users/alice') return { displayNameLower: 'Alice Road' };
      if (path === 'usernames/alice road') return { userId: 'alice' };
      return null;
    },
    async findAccountDocuments(
      collection: string,
      _field: string,
      _op: string,
      uid: string
    ) {
      assert.equal(uid, 'alice');
      if (collection === 'friendships') {
        return [{ path: 'friendships/alice_bob', data: { participants: ['alice', 'bob'] } }];
      }
      if (collection === 'driveTogetherSessions') {
        return [{
          path: 'driveTogetherSessions/shared',
          data: { hostUserId: 'bob', participantIds: ['bob', 'alice'] },
        }];
      }
      return [];
    },
    async eraseAccountDocument(path: string) {
      deleted.push(path);
    },
    async eraseAccountDocumentTree(path: string) {
      deleted.push(path);
    },
    async patchAccountDocument(path: string, data: Record<string, unknown>) {
      patched.push({ path, data });
    },
    async listAccountCollectionDocuments() {
      return [
        { path: 'verified_route_ids/alice_old-route' },
        { path: 'verified_route_ids/bob_other-route' },
      ];
    },
  };
  const dependencies: AccountDeletionDependencies = {
    firestore: firestore as any,
    async eraseStoragePrefix(uid: string) {
      events.push(`storage:${uid}`);
      if (options.storageFails) throw new Error('storage unavailable');
    },
    async eraseAuthUser(uid: string) {
      events.push(`auth:${uid}`);
    },
  };
  return { dependencies, events, deleted, patched };
}

test('account deletion erases only records derived from the verified UID', async () => {
  const h = harness();
  await deleteVerifiedAccount('alice', h.dependencies);

  assert.ok(h.deleted.includes('friendships/alice_bob'));
  assert.ok(h.deleted.includes('verified_route_ids/alice_old-route'));
  assert.ok(!h.deleted.includes('verified_route_ids/bob_other-route'));
  assert.deepEqual(h.patched.find((entry) => entry.path === 'driveTogetherSessions/shared'), {
    path: 'driveTogetherSessions/shared',
    data: { participantIds: ['bob'] },
  });
  assert.deepEqual(h.events, ['storage:alice', 'auth:alice']);
});

test('authentication remains intact when required storage cleanup fails', async () => {
  const h = harness({ storageFails: true });
  await assert.rejects(
    () => deleteVerifiedAccount('alice', h.dependencies),
    /storage unavailable/
  );
  assert.deepEqual(h.events, ['storage:alice']);
});

test('invalid empty UID is rejected before any deletion starts', async () => {
  const h = harness();
  await assert.rejects(
    () => deleteVerifiedAccount('', h.dependencies),
    /Invalid authenticated user/
  );
  assert.deepEqual(h.deleted, []);
  assert.deepEqual(h.events, []);
});
