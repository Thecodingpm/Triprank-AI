---
name: firebase-review
description: Use whenever a change touches Firebase Auth, Firestore, Storage, Remote Config, Messaging, App Check, Crashlytics, indexes, rules, or Cloud Functions in this project; review security, cost, data integrity, and client/server boundaries.
---

# Firebase Review

Inspect the client call sites, data model, rules, indexes, and Functions boundary together.

- Confirm authentication and authorization assumptions for every read/write.
- Check `firestore.rules`, `storage.rules`, `firestore.indexes.json`, and relevant Functions for least privilege and correct tenant/user isolation.
- Distinguish client-safe configuration from admin credentials. Never place service-account keys, admin secrets, or private signing material in Flutter assets or source.
- Consider query/index requirements, document fan-out, listener lifetime, retries, idempotency, offline behavior, error mapping, rate limits, and cost.
- Review Storage content types/size/ownership, Remote Config defaults, notification token lifecycle, and crash/analytics data sensitivity when relevant.
- Add focused emulator/rules/backend tests or client tests for security-sensitive behavior where practical.

Report assumptions, unverified production behavior, and any required manual Firebase-console checks.
