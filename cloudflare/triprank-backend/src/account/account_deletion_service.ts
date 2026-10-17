import { FirestoreClient } from '../firebase/firestore';
import { getGoogleOAuthAccessToken } from '../firebase/oauth';
import { Env } from '../types';

const IDENTITY_SCOPE = 'https://www.googleapis.com/auth/identitytoolkit';
const STORAGE_SCOPE = 'https://www.googleapis.com/auth/devstorage.full_control';

export interface AccountDeletionDependencies {
  firestore: Pick<
    FirestoreClient,
    | 'getDoc'
    | 'findAccountDocuments'
    | 'eraseAccountDocument'
    | 'eraseAccountDocumentTree'
    | 'patchAccountDocument'
    | 'listAccountCollectionDocuments'
  >;
  eraseStoragePrefix(uid: string): Promise<void>;
  eraseAuthUser(uid: string): Promise<void>;
}

async function eraseMatches(
  firestore: AccountDeletionDependencies['firestore'],
  collectionId: string,
  fieldPath: string,
  op: 'EQUAL' | 'ARRAY_CONTAINS',
  uid: string,
  allDescendants = false
): Promise<void> {
  const matches = await firestore.findAccountDocuments(
    collectionId,
    fieldPath,
    op,
    uid,
    allDescendants
  );
  for (const match of matches) {
    await firestore.eraseAccountDocumentTree(match.path);
  }
}

async function releaseUsername(
  firestore: AccountDeletionDependencies['firestore'],
  uid: string,
  displayNameLower: unknown
): Promise<void> {
  const username = typeof displayNameLower === 'string'
    ? displayNameLower.trim().toLowerCase()
    : '';
  if (!username) return;

  const path = `usernames/${username}`;
  const reservation = await firestore.getDoc(path);
  if (!reservation) return;
  const owners = Array.isArray(reservation.legacyOwners)
    ? reservation.legacyOwners.filter((owner): owner is string => typeof owner === 'string')
    : [];
  if (reservation.userId !== uid && !owners.includes(uid)) return;

  const remaining = owners.filter((owner) => owner !== uid);
  if (remaining.length === 0) {
    await firestore.eraseAccountDocument(path);
  } else if (reservation.userId === uid) {
    await firestore.patchAccountDocument(path, {
      userId: remaining[0],
      legacyOwners: remaining.slice(1),
    });
  } else {
    await firestore.patchAccountDocument(path, { legacyOwners: remaining });
  }
}

/**
 * Erases data for the already-verified Firebase UID.
 *
 * Every operation is idempotent. Firebase Authentication is removed last so a
 * transient Firestore or Storage error leaves the user able to retry instead
 * of orphaning data behind an already-deleted login.
 */
export async function deleteVerifiedAccount(
  uid: string,
  dependencies: AccountDeletionDependencies
): Promise<void> {
  if (!uid || uid.length > 128) throw new Error('Invalid authenticated user.');
  const { firestore } = dependencies;
  const profile = await firestore.getDoc(`users/${uid}`);

  for (const collection of [
    'friendships',
    'friend_requests',
    'driver_battles',
    'live_battles',
  ]) {
    await eraseMatches(firestore, collection, 'participants', 'ARRAY_CONTAINS', uid);
  }
  await eraseMatches(firestore, 'friend_invites', 'ownerUid', 'EQUAL', uid);
  await eraseMatches(firestore, 'friends', 'uid', 'EQUAL', uid, true);
  await eraseMatches(firestore, 'blocks', 'uid', 'EQUAL', uid, true);

  const sessions = await firestore.findAccountDocuments(
    'driveTogetherSessions',
    'participantIds',
    'ARRAY_CONTAINS',
    uid
  );
  for (const session of sessions) {
    if (session.data.hostUserId === uid) {
      await firestore.eraseAccountDocumentTree(session.path);
      continue;
    }
    const participantIds = Array.isArray(session.data.participantIds)
      ? session.data.participantIds.filter((id) => id !== uid)
      : [];
    await firestore.patchAccountDocument(session.path, { participantIds });
    await firestore.eraseAccountDocumentTree(`${session.path}/participants/${uid}`);
  }

  for (const path of [
    `leaderboard/${uid}`,
    `live_presence/${uid}`,
    `premium_grants/${uid}`,
    `store_access/${uid}`,
    `user_profiles/${uid}`,
    `verified_trips/${uid}`,
  ]) {
    await firestore.eraseAccountDocumentTree(path);
  }

  const verifiedRouteMatches = await firestore.findAccountDocuments(
    'verified_route_ids',
    'userId',
    'EQUAL',
    uid
  );
  const legacyRouteMatches = (await firestore.listAccountCollectionDocuments(
    'verified_route_ids'
  )).filter((document) => document.path.startsWith(`verified_route_ids/${uid}_`));
  const routePaths = new Set([
    ...verifiedRouteMatches.map((document) => document.path),
    ...legacyRouteMatches.map((document) => document.path),
  ]);
  for (const path of routePaths) await firestore.eraseAccountDocument(path);

  await releaseUsername(firestore, uid, profile?.displayNameLower);
  await firestore.eraseAccountDocumentTree(`users/${uid}`);

  // Storage failure is fatal here: Auth remains intact so deletion can retry.
  await dependencies.eraseStoragePrefix(uid);
  await dependencies.eraseAuthUser(uid);
}

export function createGoogleAccountDeletionDependencies(
  env: Env,
  firestore: FirestoreClient,
  fetcher: typeof fetch = globalThis.fetch.bind(globalThis)
): AccountDeletionDependencies {
  if (!env.GOOGLE_CLIENT_EMAIL || !env.GOOGLE_PRIVATE_KEY) {
    throw new Error('Account deletion credentials are not configured.');
  }
  const projectId = env.FIREBASE_PROJECT_ID || 'triprank-46696';
  const bucket = env.FIREBASE_STORAGE_BUCKET || `${projectId}.firebasestorage.app`;

  const accessToken = (scope: string) =>
    getGoogleOAuthAccessToken(env.GOOGLE_CLIENT_EMAIL!, env.GOOGLE_PRIVATE_KEY!, [scope]);

  return {
    firestore,
    eraseStoragePrefix: async (uid: string) => {
      const token = await accessToken(STORAGE_SCOPE);
      let pageToken = '';
      do {
        const url = new URL(
          `https://storage.googleapis.com/storage/v1/b/${encodeURIComponent(bucket)}/o`
        );
        url.searchParams.set('prefix', `users/${uid}/`);
        url.searchParams.set('fields', 'items(name),nextPageToken');
        if (pageToken) url.searchParams.set('pageToken', pageToken);
        const list = await fetcher(url.toString(), {
          headers: { Authorization: `Bearer ${token}` },
        });
        if (!list.ok) {
          throw new Error(`Account storage listing failed (${list.status}).`);
        }
        const body = (await list.json()) as {
          items?: Array<{ name: string }>;
          nextPageToken?: string;
        };
        for (const object of body.items || []) {
          const deletion = await fetcher(
            `https://storage.googleapis.com/storage/v1/b/${encodeURIComponent(bucket)}/o/${encodeURIComponent(object.name)}`,
            {
              method: 'DELETE',
              headers: { Authorization: `Bearer ${token}` },
            }
          );
          if (!deletion.ok && deletion.status !== 404) {
            throw new Error(`Account storage deletion failed (${deletion.status}).`);
          }
        }
        pageToken = body.nextPageToken || '';
      } while (pageToken);
    },
    eraseAuthUser: async (uid: string) => {
      const token = await accessToken(IDENTITY_SCOPE);
      const response = await fetcher(
        `https://identitytoolkit.googleapis.com/v1/projects/${encodeURIComponent(projectId)}/accounts:delete`,
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${token}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ localId: uid }),
        }
      );
      if (!response.ok && response.status !== 404) {
        throw new Error(`Firebase Authentication deletion failed (${response.status}).`);
      }
    },
  };
}
