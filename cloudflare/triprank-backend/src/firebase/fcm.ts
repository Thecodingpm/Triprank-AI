import { FirestoreClient } from './firestore';
import { getGoogleOAuthAccessToken } from './oauth';

export interface FcmConfig {
  projectId: string;
  clientEmail?: string;
  privateKey?: string;
}

export async function sendDriveTogetherNotification(
  firestore: FirestoreClient,
  config: FcmConfig,
  userIds: string[],
  title: string,
  body: string,
  sessionId: string,
  type: string
): Promise<void> {
  if (!userIds.length) return;
  if (!config.clientEmail || !config.privateKey) {
    // If service account is not yet configured, gracefully skip FCM
    return;
  }

  try {
    const docPaths = userIds.map((uid) => `users/${uid}`);
    const docs = await firestore.getBatchDocs(docPaths);

    const tokens: string[] = [];
    for (const [, profile] of docs.entries()) {
      const token = profile?.fcmToken;
      if (typeof token === 'string' && token.length > 20) {
        tokens.push(token);
      }
    }

    const uniqueTokens = [...new Set(tokens)];
    if (!uniqueTokens.length) return;

    const accessToken = await getGoogleOAuthAccessToken(config.clientEmail, config.privateKey, [
      'https://www.googleapis.com/auth/firebase.messaging',
    ]);

    const url = `https://fcm.googleapis.com/v1/projects/${config.projectId}/messages:send`;

    await Promise.allSettled(
      uniqueTokens.map(async (token) => {
        const payload = {
          message: {
            token,
            notification: { title, body },
            data: { type, sessionId, route: '/friends' },
            android: { priority: 'high' },
            apns: {
              payload: {
                aps: { sound: 'default' },
              },
            },
          },
        };

        const res = await fetch(url, {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${accessToken}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify(payload),
        });

        if (!res.ok) {
          const errText = await res.text();
          console.warn(`FCM message send failed (${res.status}): ${errText}`);
        }
      })
    );
  } catch (error) {
    console.error('sendDriveTogetherNotification failed', error);
  }
}
