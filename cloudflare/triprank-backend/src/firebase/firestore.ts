import { getGoogleOAuthAccessToken } from './oauth';

export interface FirestoreConfig {
  projectId: string;
  clientEmail?: string;
  privateKey?: string;
}

export interface FirestoreClientOptions {
  fetcher?: typeof fetch;
  authHeaderProvider?: () => Promise<string>;
  sleep?: (milliseconds: number) => Promise<void>;
  random?: () => number;
  maxTransactionAttempts?: number;
}

export class FirestoreTransactionContentionError extends Error {
  readonly code = 'FIRESTORE_CONTENTION';
  readonly attempts: number;

  constructor(attempts: number) {
    super('Drive Together is busy updating. Please try again.');
    this.name = 'FirestoreTransactionContentionError';
    this.attempts = attempts;
  }
}

class FirestoreRestError extends Error {
  readonly status: number;
  readonly firestoreStatus: string | null;
  readonly retryableContention: boolean;

  constructor(operation: string, status: number, responseBody: string) {
    let firestoreStatus: string | null = null;
    try {
      const parsed = JSON.parse(responseBody) as { error?: { status?: unknown } };
      if (typeof parsed.error?.status === 'string') {
        firestoreStatus = parsed.error.status;
      }
    } catch {
      // A non-JSON response is still represented by a safe internal error.
    }
    super(`${operation} failed.`);
    this.name = 'FirestoreRestError';
    this.status = status;
    this.firestoreStatus = firestoreStatus;
    this.retryableContention =
      status === 409 || firestoreStatus === 'ABORTED';
  }
}

export type FirestoreValue =
  | { nullValue: null }
  | { booleanValue: boolean }
  | { integerValue: string }
  | { doubleValue: number }
  | { timestampValue: string }
  | { stringValue: string }
  | { bytesValue: string }
  | { referenceValue: string }
  | { geoPointValue: { latitude: number; longitude: number } }
  | { arrayValue: { values?: FirestoreValue[] } }
  | { mapValue: { fields?: Record<string, FirestoreValue> } };

export function jsToFirestoreValue(val: any): FirestoreValue {
  if (val === null || val === undefined) {
    return { nullValue: null };
  }
  if (typeof val === 'boolean') {
    return { booleanValue: val };
  }
  if (typeof val === 'number') {
    if (Number.isInteger(val)) {
      return { integerValue: val.toString() };
    }
    return { doubleValue: val };
  }
  if (typeof val === 'string') {
    return { stringValue: val };
  }
  if (val instanceof Date) {
    return { timestampValue: val.toISOString() };
  }
  if (Array.isArray(val)) {
    return {
      arrayValue: {
        values: val.map(jsToFirestoreValue),
      },
    };
  }
  if (typeof val === 'object') {
    const fields: Record<string, FirestoreValue> = {};
    for (const [k, v] of Object.entries(val)) {
      if (v !== undefined) {
        fields[k] = jsToFirestoreValue(v);
      }
    }
    return { mapValue: { fields } };
  }
  return { stringValue: String(val) };
}

export function firestoreValueToJs(val: FirestoreValue): any {
  if ('nullValue' in val) return null;
  if ('booleanValue' in val) return val.booleanValue;
  if ('integerValue' in val) return parseInt(val.integerValue, 10);
  if ('doubleValue' in val) return val.doubleValue;
  if ('stringValue' in val) return val.stringValue;
  if ('timestampValue' in val) return Date.parse(val.timestampValue);
  if ('arrayValue' in val) {
    return (val.arrayValue.values || []).map(firestoreValueToJs);
  }
  if ('mapValue' in val) {
    const res: Record<string, any> = {};
    const fields = val.mapValue.fields || {};
    for (const [k, v] of Object.entries(fields)) {
      res[k] = firestoreValueToJs(v);
    }
    return res;
  }
  return null;
}

export function jsToFirestoreDocument(data: Record<string, any>): { fields: Record<string, FirestoreValue> } {
  const fields: Record<string, FirestoreValue> = {};
  for (const [k, v] of Object.entries(data)) {
    if (v !== undefined) {
      fields[k] = jsToFirestoreValue(v);
    }
  }
  return { fields };
}

export function firestoreDocumentToJs(doc: { fields?: Record<string, FirestoreValue>; name?: string }): Record<string, any> {
  const res: Record<string, any> = {};
  const fields = doc.fields || {};
  for (const [k, v] of Object.entries(fields)) {
    res[k] = firestoreValueToJs(v);
  }
  return res;
}

export interface FirestoreWrite {
  update?: {
    name: string;
    fields: Record<string, FirestoreValue>;
  };
  updateMask?: {
    fieldPaths: string[];
  };
  currentDocument?: {
    exists?: boolean;
  };
  delete?: string;
}

export interface FirestoreTransaction {
  get(docPath: string): Promise<{ exists: boolean; data: () => Record<string, any> | undefined }>;
  queryParticipants(sessionPath: string): Promise<Array<{ id: string; data: () => Record<string, any> }>>;
  queryOpenDriveSessionsFor(uid: string): Promise<Array<{ id: string; refPath: string; data: () => Record<string, any> }>>;
  create(docPath: string, data: Record<string, any>): void;
  update(docPath: string, data: Record<string, any>): void;
  set(docPath: string, data: Record<string, any>): void;
  delete(docPath: string): void;
}

export class FirestoreClient {
  private config: FirestoreConfig;
  private baseUrl: string;
  private fetcher: typeof fetch;
  private authHeaderProvider?: () => Promise<string>;
  private sleep: (milliseconds: number) => Promise<void>;
  private random: () => number;
  private maxTransactionAttempts: number;

  constructor(config: FirestoreConfig, options: FirestoreClientOptions = {}) {
    this.config = config;
    this.baseUrl = `https://firestore.googleapis.com/v1/projects/${config.projectId}/databases/(default)/documents`;
    this.fetcher = options.fetcher ?? globalThis.fetch.bind(globalThis);
    this.authHeaderProvider = options.authHeaderProvider;
    this.sleep =
      options.sleep ??
      ((milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds)));
    this.random = options.random ?? Math.random;
    this.maxTransactionAttempts = Math.max(
      1,
      Math.min(5, options.maxTransactionAttempts ?? 4)
    );
  }

  private async getAuthHeader(): Promise<string> {
    if (this.authHeaderProvider) return this.authHeaderProvider();
    if (!this.config.clientEmail || !this.config.privateKey) {
      throw new Error('Firestore credentials not configured (GOOGLE_CLIENT_EMAIL and GOOGLE_PRIVATE_KEY required)');
    }
    const token = await getGoogleOAuthAccessToken(this.config.clientEmail, this.config.privateKey);
    return `Bearer ${token}`;
  }

  private docName(docPath: string): string {
    const clean = docPath.replace(/^\/+|\/+$/g, '');
    return `projects/${this.config.projectId}/databases/(default)/documents/${clean}`;
  }

  async runTransaction<T>(fn: (tx: FirestoreTransaction) => Promise<T>): Promise<T> {
    const authHeader = await this.getAuthHeader();

    for (let attempt = 1; attempt <= this.maxTransactionAttempts; attempt += 1) {
      try {
        return await this.runTransactionAttempt(fn, authHeader);
      } catch (error) {
        const contention =
          error instanceof FirestoreRestError && error.retryableContention;
        if (!contention) throw error;
        if (attempt >= this.maxTransactionAttempts) {
          throw new FirestoreTransactionContentionError(attempt);
        }

        const baseDelayMs = 80 * 2 ** (attempt - 1);
        const jitterMs = Math.floor(this.random() * 80);
        console.warn('[Firestore transaction contention]', {
          attempt,
          maxAttempts: this.maxTransactionAttempts,
          status: error.status,
          firestoreStatus: error.firestoreStatus,
        });
        await this.sleep(baseDelayMs + jitterMs);
      }
    }

    throw new FirestoreTransactionContentionError(this.maxTransactionAttempts);
  }

  private async runTransactionAttempt<T>(
    fn: (tx: FirestoreTransaction) => Promise<T>,
    authHeader: string
  ): Promise<T> {

    // 1. Begin transaction
    const beginRes = await this.fetcher(`${this.baseUrl}:beginTransaction`, {
      method: 'POST',
      headers: {
        Authorization: authHeader,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ options: { readWrite: {} } }),
    });

    if (!beginRes.ok) {
      const err = await beginRes.text();
      throw new FirestoreRestError(
        'Begin Firestore transaction',
        beginRes.status,
        err
      );
    }

    const { transaction } = (await beginRes.json()) as { transaction: string };

    const writes: FirestoreWrite[] = [];

    const tx: FirestoreTransaction = {
      get: async (docPath: string) => {
        const fullPath = this.docName(docPath);
        const res = await this.fetcher(`${this.baseUrl}:batchGet`, {
          method: 'POST',
          headers: {
            Authorization: authHeader,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            documents: [fullPath],
            transaction,
          }),
        });

        if (!res.ok) {
          const err = await res.text();
          throw new FirestoreRestError('Firestore transaction read', res.status, err);
        }

        const results = (await res.json()) as Array<{ found?: { fields: Record<string, FirestoreValue> }; missing?: string }>;
        const first = results[0];
        if (first && first.found) {
          const parsed = firestoreDocumentToJs(first.found);
          return {
            exists: true,
            data: () => parsed,
          };
        }
        return {
          exists: false,
          data: () => undefined,
        };
      },

      queryParticipants: async (sessionPath: string) => {
        const parent = this.docName(sessionPath);
        const url = `https://firestore.googleapis.com/v1/${parent}:runQuery`;
        const res = await this.fetcher(url, {
          method: 'POST',
          headers: {
            Authorization: authHeader,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            structuredQuery: {
              from: [{ collectionId: 'participants' }],
            },
            transaction,
          }),
        });
        if (!res.ok) {
          if (res.status === 404) return [];
          const err = await res.text();
          throw new FirestoreRestError(
            'Firestore participant query',
            res.status,
            err
          );
        }
        const items = (await res.json()) as Array<{
          document?: { name: string; fields: Record<string, FirestoreValue> };
        }>;
        return items.flatMap((item) => {
          const doc = item.document;
          if (!doc) return [];
          const id = doc.name.split('/').pop() || '';
          const parsed = firestoreDocumentToJs(doc);
          return [{
            id,
            data: () => parsed,
          }];
        });
      },

      queryOpenDriveSessionsFor: async (uid: string) => {
        const res = await this.fetcher(`${this.baseUrl}:runQuery`, {
          method: 'POST',
          headers: {
            Authorization: authHeader,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            structuredQuery: {
              from: [{ collectionId: 'driveTogetherSessions' }],
              where: {
                fieldFilter: {
                  field: { fieldPath: 'participantIds' },
                  op: 'ARRAY_CONTAINS',
                  value: { stringValue: uid },
                },
              },
            },
            transaction,
          }),
        });

        if (!res.ok) {
          const err = await res.text();
          throw new FirestoreRestError(
            'Firestore open-session query',
            res.status,
            err
          );
        }

        const items = (await res.json()) as Array<{ document?: { name: string; fields: Record<string, FirestoreValue> } }>;
        const openSessions: Array<{ id: string; refPath: string; data: () => Record<string, any> }> = [];

        for (const item of items) {
          if (item.document) {
            const parsed = firestoreDocumentToJs(item.document);
            const status = parsed.status;
            if (status === 'lobby' || status === 'active') {
              const docName = item.document.name;
              const id = docName.split('/').pop() || '';
              const relPath = docName.replace(/^projects\/[^/]+\/databases\/[^/]+\/documents\//, '');
              openSessions.push({
                id,
                refPath: relPath,
                data: () => parsed,
              });
            }
          }
        }
        return openSessions;
      },

      create: (docPath: string, data: Record<string, any>) => {
        const fullPath = this.docName(docPath);
        writes.push({
          update: {
            name: fullPath,
            ...jsToFirestoreDocument(data),
          },
          currentDocument: { exists: false },
        });
      },

      update: (docPath: string, data: Record<string, any>) => {
        const fullPath = this.docName(docPath);
        const fieldPaths = Object.keys(data);
        writes.push({
          update: {
            name: fullPath,
            ...jsToFirestoreDocument(data),
          },
          updateMask: { fieldPaths },
          currentDocument: { exists: true },
        });
      },

      set: (docPath: string, data: Record<string, any>) => {
        const fullPath = this.docName(docPath);
        writes.push({
          update: {
            name: fullPath,
            ...jsToFirestoreDocument(data),
          },
        });
      },

      delete: (docPath: string) => {
        writes.push({
          delete: this.docName(docPath),
        });
      },
    };

    try {
      const result = await fn(tx);

      // 2. Commit transaction
      if (writes.length > 0) {
        const commitRes = await this.fetcher(`${this.baseUrl}:commit`, {
          method: 'POST',
          headers: {
            Authorization: authHeader,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            transaction,
            writes,
          }),
        });

        if (!commitRes.ok) {
          const err = await commitRes.text();
          throw new FirestoreRestError(
            'Firestore transaction commit',
            commitRes.status,
            err
          );
        }
      } else {
        // Explicitly close read-only transactions used by notification lookups.
        await this.rollbackTransaction(authHeader, transaction);
      }

      return result;
    } catch (error) {
      // Rollback transaction on failure (best effort)
      try {
        await this.rollbackTransaction(authHeader, transaction);
      } catch {
        // Ignore rollback network failures
      }
      throw error;
    }
  }

  private async rollbackTransaction(
    authHeader: string,
    transaction: string
  ): Promise<void> {
    await this.fetcher(`${this.baseUrl}:rollback`, {
      method: 'POST',
      headers: {
        Authorization: authHeader,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ transaction }),
    });
  }

  async getDoc(docPath: string): Promise<Record<string, any> | null> {
    const authHeader = await this.getAuthHeader();
    const url = `${this.baseUrl}/${docPath.replace(/^\/+/, '')}`;
    const res = await fetch(url, { headers: { Authorization: authHeader } });
    if (!res.ok) {
      if (res.status === 404) return null;
      throw new Error(`getDoc failed (${res.status}): ${await res.text()}`);
    }
    const doc = (await res.json()) as { fields?: Record<string, FirestoreValue> };
    return firestoreDocumentToJs(doc);
  }

  async getBatchDocs(docPaths: string[]): Promise<Map<string, Record<string, any> | null>> {
    const map = new Map<string, Record<string, any> | null>();
    if (docPaths.length === 0) return map;

    const authHeader = await this.getAuthHeader();
    const fullPaths = docPaths.map((p) => this.docName(p));
    const res = await fetch(`${this.baseUrl}:batchGet`, {
      method: 'POST',
      headers: {
        Authorization: authHeader,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ documents: fullPaths }),
    });

    if (!res.ok) {
      throw new Error(`getBatchDocs failed (${res.status}): ${await res.text()}`);
    }

    const items = (await res.json()) as Array<{
      found?: { name: string; fields: Record<string, FirestoreValue> };
      missing?: string;
    }>;

    for (const item of items) {
      if (item.found) {
        const parsed = firestoreDocumentToJs(item.found);
        const name = item.found.name;
        const relPath = name.replace(/^projects\/[^/]+\/databases\/[^/]+\/documents\//, '');
        map.set(relPath, parsed);
      } else if (item.missing) {
        const relPath = item.missing.replace(/^projects\/[^/]+\/databases\/[^/]+\/documents\//, '');
        map.set(relPath, null);
      }
    }
    return map;
  }

  /** Account-erasure support: find documents whose trusted field matches UID. */
  async findAccountDocuments(
    collectionId: string,
    fieldPath: string,
    op: 'EQUAL' | 'ARRAY_CONTAINS',
    uid: string,
    allDescendants = false
  ): Promise<Array<{ path: string; data: Record<string, any> }>> {
    const authHeader = await this.getAuthHeader();
    const res = await this.fetcher(`${this.baseUrl}:runQuery`, {
      method: 'POST',
      headers: { Authorization: authHeader, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        structuredQuery: {
          from: [{ collectionId, allDescendants }],
          where: {
            fieldFilter: {
              field: { fieldPath },
              op,
              value: { stringValue: uid },
            },
          },
        },
      }),
    });
    if (!res.ok) {
      throw new FirestoreRestError(
        `Firestore ${collectionId} erasure query`,
        res.status,
        await res.text()
      );
    }
    const items = (await res.json()) as Array<{
      document?: { name: string; fields?: Record<string, FirestoreValue> };
    }>;
    return items.flatMap((item) => {
      if (!item.document) return [];
      return [{
        path: item.document.name.replace(
          /^projects\/[^/]+\/databases\/[^/]+\/documents\//,
          ''
        ),
        data: firestoreDocumentToJs(item.document),
      }];
    });
  }

  /** Account-erasure support: remove one known document; missing is success. */
  async eraseAccountDocument(documentPath: string): Promise<void> {
    const authHeader = await this.getAuthHeader();
    const res = await this.fetcher(
      `${this.baseUrl}/${documentPath.replace(/^\/+/, '')}`,
      { method: 'DELETE', headers: { Authorization: authHeader } }
    );
    if (!res.ok && res.status !== 404) {
      throw new FirestoreRestError(
        'Firestore account document deletion',
        res.status,
        await res.text()
      );
    }
  }

  /** Account-erasure support: patch only specified fields on a shared document. */
  async patchAccountDocument(
    documentPath: string,
    data: Record<string, any>
  ): Promise<void> {
    const authHeader = await this.getAuthHeader();
    const url = new URL(`${this.baseUrl}/${documentPath.replace(/^\/+/, '')}`);
    for (const fieldPath of Object.keys(data)) {
      url.searchParams.append('updateMask.fieldPaths', fieldPath);
    }
    const res = await this.fetcher(
      url.toString(),
      {
        method: 'PATCH',
        headers: { Authorization: authHeader, 'Content-Type': 'application/json' },
        body: JSON.stringify(jsToFirestoreDocument(data)),
      }
    );
    if (!res.ok) {
      throw new FirestoreRestError(
        'Firestore shared document update',
        res.status,
        await res.text()
      );
    }
  }

  private async listAccountChildDocuments(
    collectionPath: string
  ): Promise<Array<{ path: string }>> {
    const authHeader = await this.getAuthHeader();
    const documents: Array<{ path: string }> = [];
    let pageToken = '';
    do {
      const url = new URL(`${this.baseUrl}/${collectionPath.replace(/^\/+/, '')}`);
      url.searchParams.set('pageSize', '300');
      if (pageToken) url.searchParams.set('pageToken', pageToken);
      const res = await this.fetcher(url.toString(), {
        headers: { Authorization: authHeader },
      });
      if (!res.ok) {
        if (res.status === 404) return documents;
        throw new FirestoreRestError(
          'Firestore account child listing',
          res.status,
          await res.text()
        );
      }
      const body = (await res.json()) as {
        documents?: Array<{ name: string }>;
        nextPageToken?: string;
      };
      documents.push(
        ...(body.documents || []).map((document) => ({
          path: document.name.replace(
            /^projects\/[^/]+\/databases\/[^/]+\/documents\//,
            ''
          ),
        }))
      );
      pageToken = body.nextPageToken || '';
    } while (pageToken);
    return documents;
  }

  /** Lists one known top-level collection for legacy account-owned IDs. */
  async listAccountCollectionDocuments(
    collectionPath: string
  ): Promise<Array<{ path: string }>> {
    return this.listAccountChildDocuments(collectionPath);
  }

  private async listAccountChildCollectionIds(documentPath: string): Promise<string[]> {
    const authHeader = await this.getAuthHeader();
    const collectionIds: string[] = [];
    let pageToken = '';
    do {
      const res = await this.fetcher(
        `${this.baseUrl}/${documentPath.replace(/^\/+/, '')}:listCollectionIds`,
        {
          method: 'POST',
          headers: { Authorization: authHeader, 'Content-Type': 'application/json' },
          body: JSON.stringify({ pageSize: 100, pageToken: pageToken || undefined }),
        }
      );
      if (!res.ok) {
        if (res.status === 404) return collectionIds;
        throw new FirestoreRestError(
          'Firestore account collection listing',
          res.status,
          await res.text()
        );
      }
      const body = (await res.json()) as {
        collectionIds?: string[];
        nextPageToken?: string;
      };
      collectionIds.push(...(body.collectionIds || []));
      pageToken = body.nextPageToken || '';
    } while (pageToken);
    return collectionIds;
  }

  /** Recursively removes only the explicitly supplied user's document tree. */
  async eraseAccountDocumentTree(documentPath: string): Promise<void> {
    const childCollections = await this.listAccountChildCollectionIds(documentPath);
    for (const collectionId of childCollections) {
      const children = await this.listAccountChildDocuments(
        `${documentPath}/${collectionId}`
      );
      for (const child of children) {
        await this.eraseAccountDocumentTree(child.path);
      }
    }
    await this.eraseAccountDocument(documentPath);
  }
}
