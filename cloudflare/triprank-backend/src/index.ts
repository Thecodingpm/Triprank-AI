import { Env } from './types';
import { verifyFirebaseIdToken } from './auth/verify_token';
import { FirestoreClient } from './firebase/firestore';
import { handleDriveTogetherAction } from './drive_together/drive_together_service';
import {
  createGoogleAccountDeletionDependencies,
  deleteVerifiedAccount,
} from './account/account_deletion_service';

const MAX_BODY_BYTES = 64 * 1024; // 64 KB

const ALLOWED_ACTIONS = new Set([
  'create',
  'accept',
  'decline',
  'ready',
  'setDestination',
  'start',
  'driving',
  'arrived',
  'finish',
  'leave',
  'submitSummary',
  'cancel',
]);

function jsonResponse(data: any, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'Content-Type': 'application/json',
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Authorization, Content-Type',
    },
  });
}

function errorResponse(message: string, status: number, code: string): Response {
  return jsonResponse(
    {
      error: {
        message,
        status: code,
      },
    },
    status
  );
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);

    // CORS preflight
    if (request.method === 'OPTIONS') {
      return new Response(null, {
        status: 204,
        headers: {
          'Access-Control-Allow-Origin': '*',
          'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
          'Access-Control-Allow-Headers': 'Authorization, Content-Type',
          'Access-Control-Max-Age': '86400',
        },
      });
    }

    // Health check
    if (request.method === 'GET' && url.pathname === '/') {
      return jsonResponse({
        ok: true,
        service: 'triprank-backend',
        worker: 'triprank-backend',
        project: env.FIREBASE_PROJECT_ID || 'triprank-46696',
      });
    }

    // Target route: /drive-together (also support /driveTogether for backwards compatibility)
    const isDriveTogetherRoute =
      url.pathname === '/drive-together' ||
      url.pathname === '/driveTogether' ||
      (url.pathname === '/' && request.method === 'POST');
    const isDeleteAccountRoute = url.pathname === '/deleteAccount';

    if (!isDriveTogetherRoute && !isDeleteAccountRoute) {
      return errorResponse('Not found', 404, 'NOT_FOUND');
    }

    if (request.method !== 'POST') {
      return errorResponse('Method not allowed', 405, 'METHOD_NOT_ALLOWED');
    }

    // 1. Abuse protection: payload size limit
    const contentLength = request.headers.get('content-length');
    if (contentLength && parseInt(contentLength, 10) > MAX_BODY_BYTES) {
      return errorResponse('Payload too large', 413, 'PAYLOAD_TOO_LARGE');
    }

    // 2. Cryptographic Authentication
    const authHeader = request.headers.get('authorization') || '';
    if (!authHeader.toLowerCase().startsWith('bearer ')) {
      return errorResponse('Sign in first.', 401, 'UNAUTHENTICATED');
    }

    const token = authHeader.slice(7).trim();
    if (!token) {
      return errorResponse('Sign in first.', 401, 'UNAUTHENTICATED');
    }

    const projectId = env.FIREBASE_PROJECT_ID || 'triprank-46696';
    let user;
    try {
      user = await verifyFirebaseIdToken(token, projectId);
    } catch (authError: any) {
      return errorResponse(
        authError.message || 'Could not verify Firebase token.',
        401,
        'UNAUTHENTICATED'
      );
    }

    // 3. Body Parsing & Action Validation
    let rawBody: string;
    try {
      rawBody = await request.text();
    } catch {
      return errorResponse('Failed to read request body', 400, 'INVALID_ARGUMENT');
    }

    if (rawBody.length > MAX_BODY_BYTES) {
      return errorResponse('Payload too large', 413, 'PAYLOAD_TOO_LARGE');
    }

    let parsed: any;
    try {
      parsed = JSON.parse(rawBody);
    } catch {
      return errorResponse('Malformed JSON in request body', 400, 'INVALID_ARGUMENT');
    }

    // Handle both { data: { action: ... } } and direct { action: ... }
    const input = (parsed && typeof parsed === 'object' && 'data' in parsed && typeof parsed.data === 'object')
      ? parsed.data
      : parsed;

    if (!input || typeof input !== 'object') {
      return errorResponse('Invalid input payload', 400, 'INVALID_ARGUMENT');
    }

    // 4. Privileged Firestore Execution
    const firestore = new FirestoreClient({
      projectId,
      clientEmail: env.GOOGLE_CLIENT_EMAIL,
      privateKey: env.GOOGLE_PRIVATE_KEY,
    });

    try {
      if (isDeleteAccountRoute) {
        const confirmation = input.confirmation;
        if (confirmation !== 'DELETE_MY_ACCOUNT') {
          return errorResponse(
            'Account deletion confirmation is required.',
            400,
            'INVALID_ARGUMENT'
          );
        }
        const dependencies = createGoogleAccountDeletionDependencies(env, firestore);
        await deleteVerifiedAccount(user.uid, dependencies);
        return jsonResponse({ result: { deleted: true } }, 200);
      }

      const action = input.action;
      if (!action || typeof action !== 'string' || !ALLOWED_ACTIONS.has(action)) {
        return errorResponse(
          `Invalid or unsupported Drive Together action: ${action || 'none'}`,
          400,
          'INVALID_ARGUMENT'
        );
      }
      const result = await handleDriveTogetherAction(firestore, env, user.uid, input);
      return jsonResponse({ result }, 200);
    } catch (e: any) {
      const msg: string = e.message || 'Request failed.';

      if (e?.code === 'FIRESTORE_CONTENTION') {
        return errorResponse(
          'Drive Together is busy updating. Please try again.',
          409,
          'TEMPORARY_CONTENTION'
        );
      }

      // Map to standard HTTP semantics
      if (
        msg.includes('Only the host') ||
        msg.includes('not part of this session') ||
        msg.includes('Permission')
      ) {
        return errorResponse(msg, 403, 'PERMISSION_DENIED');
      }
      if (msg.includes('unavailable') || msg.includes('not found') || msg.includes('No document')) {
        return errorResponse(msg, 404, 'NOT_FOUND');
      }
      if (
        msg.includes('already have an open') ||
        msg.includes('Leave your other') ||
        msg.includes('already')
      ) {
        return errorResponse(msg, 409, 'ALREADY_EXISTS');
      }
      if (
        msg.includes('Firestore credentials not configured') ||
        msg.includes('Google OAuth token exchange failed')
      ) {
        // Safe message without leaking credentials
        return errorResponse(
          'Drive Together service is temporarily unavailable. Server credentials configuration required.',
          503,
          'UNAVAILABLE'
        );
      }

      // Precondition failure / validation error
      return errorResponse(msg, 400, 'FAILED_PRECONDITION');
    }
  },
};
