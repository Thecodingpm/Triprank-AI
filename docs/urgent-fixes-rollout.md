# TripRank urgent fixes — Android / Google Play

## Implemented locally

- Premium access now comes from the exact RevenueCat `pro` entitlement or a server-only, expiring promotional grant. Revocation, expiration, app resume and account changes recompute access. Local preferences, user profile flags, demo referral counters and hardcoded codes cannot grant release access.
- The paywall displays and purchases the exact selected billing period. Missing monthly/annual/lifetime packages are unavailable rather than falling back to a different period. Displayed prices and discounts use the actual store packages.
- SQLite trip history, stats, achievements and notifications are scoped to the authenticated UID. Account changes rebuild cached views, cancel battle streams and reject delayed requests. Cloud uploads cannot switch their owner midway. Signing out saves an active trip first.
- Firestore clients can edit only their own profile fields and owned trip records. Premium grants, referrals, promo inventory, battle mutations and ranking values are server-only. Battles are readable only by participants.
- Authenticated callable functions validate promo/referral redemption and battle transitions in transactions. Challenge participants use independently computed route summaries; the server decides results. Live telemetry is limited to the caller's own side, bounded by elapsed server time; bots and finish times are server computed.
- Rankings use server-derived summaries from owned V2 route blobs. Duplicate route payloads cannot be added under multiple IDs. Out-of-order trip triggers cannot overwrite newer edits/deletes. Store badges use a canonical RevenueCat subscriber lookup.

The unused iOS key is intentionally untouched: this rollout targets Google Play only.

## Verification

- 35 targeted Flutter regression tests passed, including real SQLite isolation, cloud restore, delayed history response, expiration/revocation, referral tampering, plan selection, subscription gates and paywall video lifecycle.
- 12 server domain tests passed.
- 14 Firestore emulator rules/handler tests passed, including atomic single-use promo redemption and concurrent room joining.
- Full Flutter suite: 236 passed, 19 failed. The failed case names exactly match the pre-change inspection baseline: dashboard layout overflows and older UI expectations. No new failing cases in that run. The additional delayed history test passed separately afterward.
- Static analysis: no errors or warnings; informational lint suggestions remain.
- Android debug APK built successfully: `build/app/outputs/flutter-apk/app-debug.apk`. This verifies compilation, not a Play-signed production release.

No Android device was connected during verification. These checks do not verify device playback or a real Google Play purchase, restore or refund. Test those through a Play internal-testing install with a licensed test account and the real RevenueCat offering before releasing.

## Production rollout — not executed

This repository's changes do not change live Firebase until deployed. Existing published clients write sensitive fields directly and will lose those operations after the rules change; coordinate an Android update and enforce a minimum version or an explicit maintenance window. Leaving old permissive rules active leaves the original vulnerability active.

1. Confirm Firebase project `triprank-46696`, RevenueCat Android offering and `pro` entitlement. Existing public Android API key is used for the read-only server subscriber lookup. Firebase Functions requires an enabled billing plan and deployment credentials.
2. Deploy the backend first, with an Admin SDK account authorized for Firestore and the route bucket:
   `firebase deploy --project triprank-46696 --only functions:triprank`
3. Prepare the Android build for Play internal testing. Verify account switching, promo/referral flows, V2 route upload and server ranking, private/public battle flows, expiration and real Play purchases/restores.
4. Review an Admin SDK dry run of existing ranking migration:
   `node functions/scripts/backfill.js --project=triprank-46696`
   This is read-only unless `--apply` is provided. Use Application Default Credentials; do not place service-account keys in the app or repository.
5. During the coordinated release window, deploy the restrictive rules:
   `firebase deploy --project triprank-46696 --only firestore:rules`
   Then run the reviewed migration with `--apply`. Investigate every reported migration/store error. Repeat after any overlap with older writes; functions are idempotent for unchanged trips.
6. Enable the updated Android release/minimum version, then monitor callable errors, verification trigger retries and purchases. Do not roll rules back to the permissive version as a routine workaround.

## Migration limits to resolve before release

- The old shared `trippulse.db` is preserved untouched because its rows have no reliable account owner. Cloud trips restore into each account's new database. Local-only legacy trips need deliberate, owner-confirmed recovery; they are not silently assigned to whichever person logs in first.
- Only V2 route payloads are currently independently verified. Legacy or missing route files remain in personal history but do not supply trusted public ranking values. Backfill reports missing-file errors for investigation; never accept their client-supplied score as a substitute.
- Public ranking scores/XP now follow the server's route-based calculation, and client challenge points no longer count. Local achievements and XP remain per account. Align the public XP/challenge reward formula with the intended product rules before release; do not restore client-writable ranking points.
- Historical promotional flags and local referral counters are intentionally not migrated into grants. If an existing promotion is legitimate, verify its origin administratively and create an expiring `premium_grants/{uid}` document through trusted Admin tooling.
- Plausibility checks prevent direct arbitrary score/result writes; they do not attest that a GPS route was physically driven. App Check/device attestation and stronger fraud detection are separate hardening work.

RevenueCat references: [subscriber API](https://www.revenuecat.com/docs/api-v1/customers), [API authentication](https://www.revenuecat.com/docs/api-v1).

## Deployment attempt — 2026-10-05

Backend deployment to `triprank-46696` was attempted after user authorization. Firebase rejected deployment because the project requires the Blaze plan to enable Artifact Registry and the required Functions build APIs. No successful function deployment was reported. Restrictive Firestore rules and production backfill were not applied because their supporting backend is unavailable. Upgrade billing in the Firebase console, then retry backend deployment before applying rules.

## Referral removal — 2026-10-05

Referral entry screen, route, Share & Earn paywall section, service, local activation methods and backend referral callable exports were removed at user request. Existing referral preference keys are still cleared on logout; legacy records remain denied by the default rules. Existing legitimate grants are not revoked by this UI removal. No production data was deleted and no Firebase deployment was performed. Earlier referral verification counts describe the pre-removal test run.
