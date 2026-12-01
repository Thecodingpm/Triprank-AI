# TripRank — Audit & Fix Handoff

Last updated: 2026-11-30
Repo: `/Users/ahmadmuaaz/Developer/TripRankAi-Recovery-20261009`
Branch: `feat/animated-welcome`

Use this file to pick the work back up on another machine/account. It records
what we are doing, the open questions, what is already fixed, and what is next.

---

## 1. What we are doing

A full bug audit and fix pass across the app, driven by real user reports:

- Trips not saving / trips "stopping" unexpectedly.
- The dashboard showing the wrong state after a drive.
- Data loss (trip disappearing after end).
- Scores/leaderboard not updating.
- General frontend correctness (setState-after-dispose, build-time side
  effects, missing error states, dead code).

Two full commits of work are done:

| Commit | Contents |
| --- | --- |
| `ef29723` | GPS pipeline, trip save, checkpoint recovery, scoring, DB indices, UI refresh (54 files) |
| `5396058` | Frontend audit fixes + the "rejected trip blanks dashboard" fix (9 files) |

`flutter analyze` is clean on both.

---

## 2. The bug you reported (and what it was)

> "I start a new trip, immediately end & save, and the UI goes back to the
> 'no trip' screen. It also says 'drive at least 25 metres'. Why? It was 10
> before, now 25. That's a big issue."

There were actually **three separate problems** bundled together:

### 2a. "Drive at least 25 metres" shown even when it isn't the reason
`stopTrip()` returned `null` for two very different cases:
1. the trip really was too short, and
2. the database write failed.

The screen always printed the "25 metres" message, so a failed save on a real
50 km drive told the user to drive further. **Fixed**: `stopTrip()` now reports
`TripStopOutcome { saved, tooShort, saveFailed }` and the UI shows the right
message for each.

### 2b. The dashboard showed "no trips" after ending a trip
`dashboardTripsProvider` returned `const []` whenever a recording was active.
That empty list stayed cached and leaked into the idle view through
`valueOrNull`, so the dashboard rendered the first-drive ("no trips") screen
even though the account had history — especially visible when the follow-up
Firestore refresh errored (which it does on your account right now, see §5).
**Fixed**: the provider no longer returns an empty sentinel; the dashboard
already swaps to `ActiveDriveView` during a drive, so the sentinel was never
needed.

### 2c. A load failure also looked like "no trips"
`_DashboardHomeView` treated `hasError` as "empty". **Fixed**: it now shows a
"Could not load your trips / RETRY" screen, and keeps the spinner during a
refresh that has no prior answer.

### Why the number moved 10 → 25
In this repo the threshold has been `25.0` since the initial commit
(`git log -S"metres to save a trip"`), so the "10" you remember is from an
older/pre-recovery build. **The current working tree sets it back to `10.0`**
(uncommitted edit that was already present). The number is a single constant,
`TripRecordingViewModel.minTripDistanceMeters`, used both by the save check and
the message, so it can never drift again.

---

## 3. My recommendation on the minimum-distance rule

Keep a minimum, but understand what it is really doing. A saved trip currently
needs **all three**:

1. `routePoints.length >= 2`
2. `totalDistanceMeters >= 10`  (current value; ≈ two car lengths)
3. `hasGenuineMovement` — speed reached 3 km/h at least once, or the GPS
   stationary lock was legitimately exited.

10 m is already tiny, so the number is not the problem — the **third**
condition is the risky one. A slow crawl (heavy traffic) can accumulate well
over 10 m of real distance without ever tripping the speed/stationary-lock
flag, and the trip gets silently rejected. That is the most likely source of
"my trip didn't save" reports.

Options (pick one):

- **A (safest, recommended):** drop `hasGenuineMovement` when
  `totalDistanceMeters >= 100` (a real 100 m of movement is not jitter), and
  keep it only for the 10–100 m band where jitter is plausible.
- **B:** keep the logic as-is and accept the occasional false rejection.
- **C:** make the threshold configurable per user (not recommended — adds
  surface area).

I have **not** changed this yet because it changes what counts as a valid trip;
it needs your call. See §6.

---

## 4. Fixes completed in this pass

### GPS regression fix (found by the test suite, commit pending)
Raising `stationaryLockMinDisplacementMeters` from 1 m to 3 m was **wrong** and
has been reverted. At 7 km/h with 1 Hz fixes a car covers only ~2 m per sample,
so a 3 m bar meant the stationary lock never released and the trip recorded
nothing — exactly the "my trip didn't save" symptom, caused by the fix meant to
cure it. Drift protection comes from the 3.5 km/h speed gate plus three
consecutive samples, not from the distance bar.

Related changes kept:
- `stationaryLockMaxAccuracyMeters` 35 m → 65 m (urban iOS GPS is routinely
  40–65 m; the old value silently dropped those fixes).
- Speed derived from position delta **only when the platform reports no speed**
  (simulator). A reported speed — including 0.0 — is trusted, so standing GPS
  drift can no longer look like walking pace.
- Emergency stops (≤ −5 m/s² ending under 20 km/h) still fire on one sample;
  ordinary harsh braking needs two, so a single Doppler glitch at cruise no
  longer costs the driver score.
- Dashboard error state was unreachable: an `AsyncError` has no value, so the
  spinner branch matched first. Errors now render "COULD NOT LOAD YOUR TRIPS".
- Trip history keeps its repository watch: re-creating the view model on
  account switch is what stops account A's delayed response landing in
  account B's history.

### Trip recording
- `stopTrip()` reports `TripStopOutcome` (`saved` / `tooShort` / `saveFailed`).
- Minimum distance centralised as `TripRecordingViewModel.minTripDistanceMeters`.
- DB save failure now resets to idle (no more stuck "Saving…").

### Dashboard
- `dashboardTripsProvider` no longer returns `[]` while recording (fixes the
  "no trips" revert).
- Load errors show a retry screen instead of the first-drive hero.
- Spinner kept during a refresh with no previous answer (no flash).
- `_ScoreTrend.shouldRepaint` compares values instead of list identity.

### Live drive
- Arrival detection is one-shot (`_hasMarkedGroupArrival`,
  `_hasAnnouncedSoloArrival`) — no more repeated banner / repeated
  `markArrived()` Firestore writes on every frame near the destination.
- Arrival latches reset when a new drive starts.
- Self-marker image load moved out of `build()` into a post-frame callback.
- Event banner text is `Flexible` + ellipsis (no overflow on long names).
- `mounted` guard after `stopTrip()`.

### Leaderboard
- Submits the score **before** loading, removing the submit/load race.
- `mounted` guards before state writes.
- Unranked users no longer get a fake `85.0` / grade `B` entry.
- Removed the `ref.watch(tripRepositoryProvider)` that rebuilt the whole
  view model on every repository change.

### Trip history
- Load errors are now surfaced with a RETRY button (previously silently showed
  "no trips yet").
- Stale `error` cleared on successful load.
- `deleteTrip()` handles failures and updates the list.
- Removed the redundant repository watch.
- Replaced deprecated `MaterialButton`; uses `AppRoutes.dashboard` instead of
  a hardcoded `'/'`.

### You screen
- Removed the redundant `didChangeDependencies` reload (double DB reads).
- Distance respects the metric/imperial preference.

### Router
- `/live-drive` added to `_protectedRoutes` (was reachable without setup/auth
  gating, unlike `/driving-dashboard`).

---

## 5. Environment blockers (not code bugs)

- **Firebase Storage quota exceeded** — cloud route upload fails. The trip is
  still saved locally in SQLite, so nothing is lost. This is why you are
  switching cloud accounts. Expect `[CloudTripSync] cloud_route_upload_failed`
  in logs until the new project is wired up.
- **Firestore reads may also fail** while the quota is exhausted; this is what
  made the dashboard fall into the "no trips" path before §2c was fixed.
- **APNs / FCM** does not work on the simulator (`apns-token-not-set`). Test
  push notifications on a real device.
- **GPX simulation only works on the simulator**, not a real iPhone.

---

## 6. Open questions / decisions needed

1. **Minimum-trip rule** — apply option A from §3 (relax `hasGenuineMovement`
   for trips ≥ 100 m)? This is the one I'd do next.
2. **Cloud account migration** — which Firebase project should replace the
   exhausted one? Needed before cloud sync / Storage can be verified.
3. **Notification spam** — `SmartNotificationEngine.onTripCompleted` can fire
   up to 6 OS notifications per trip. Do you want a hard cap of 1–2 per trip?
   (Not changed yet.)
4. **Paywall** — disable-paywall behaviour is intentional; leaving as-is.

---

## 7. Remaining known issues (audited, not yet fixed)

Medium/low, non-crash. None of these block a trip.

- `trip_recap_screen.dart`: `setState` in `initState` fast-path; route map
  heights differ for empty vs non-empty route; `_isRouteLoading` not shown for
  non-empty routes.
- `leaderboard_screen.dart`: criteria selector only renders the distance tab;
  podium arc fills to 100% at 1000 km so all three look identical.
- `driver_score_viewmodel.dart`: `lastTripScore` uses `analyticsList.first`
  (assume newest-first — verify); three overlapping DB queries per load.
- `premium_screen.dart`: large block of unreachable UI after the two
  `isPremium` returns; multiple divergent `handleClose` closures; "Restore
  purchases" is plain text (App Store compliance risk).
- `onboarding_screen.dart`: `_ride!` / `_frequency!` force-unwraps in
  `_finish()` / `_persistProfile()`; `_step` bounds; paywall listeners
  re-registered on every rebuild.
- `sign_in_screen.dart`: `_isLoading` not reset on success; focus border never
  updates (no `FocusNode` listener).
- `notification_service.dart`: FCM `StreamSubscription` never cancelled;
  notification IDs collide within the same millisecond; weekly schedule loop
  has no iteration guard.
- `smart_notification_engine.dart`: `_ownerId` captured at construction
  (shared DB for signed-out users); DB never closed on dispose.
- `live_drive_screen.dart`: participant-state transition still detected inside
  `build()` (functionally correct, architecturally fragile); `_mapReady`
  starts `true` so the map fade-in never runs.
- `latest_drive_route_preview.dart`: `allColors![i]` has no bounds check;
  `_isFetchingLazyRoute` can stay `true` if unmounted mid-fetch.
- `leaderboard_entry.dart`: `props` only compares 4 of 17 fields.
- Duplicate `_GridPainter` in `you_screen.dart` and `premium_screen.dart`.

---

## 8. How to run and test

```bash
cd /Users/ahmadmuaaz/Developer/TripRankAi-Recovery-20261009

# Static checks
flutter analyze
dart format --output=none --set-exit-if-changed lib

# Run on the simulator (ID may change; `xcrun simctl list devices booted`)
flutter run -d 4E893E94-B345-42D5-92A4-D7F1E2343D97 \
  --dart-define=FLUTTER_ENV=development

# Simulate a drive along the bundled DHA route (403 pts, ~3.9 km).
# --interval=1 is required: without it Mapbox's jump filter drops points.
xcrun simctl location start --speed=14 --interval=1 \
  4E893E94-B345-42D5-92A4-D7F1E2343D97 \
  ios/Runner/triprank_test_drive.gpx

# Stop the simulation
xcrun simctl location stop 4E893E94-B345-42D5-92A4-D7F1E2343D97
```

### Manual test checklist

1. Start a trip, drive the GPX route, end it → trip saves, recap shows a
   score, dashboard updates without a manual refresh.
2. Start a trip and end it immediately without moving → the message should say
   "Trip too short…", and the dashboard must **still show your existing trip**
   (this is the regression fixed in §2b).
3. Kill the app mid-trip, relaunch → splash recovers the checkpoint and offers
   to save/continue.
4. Open Leaderboard after a trip → your score appears (previously always
   missing).
5. Trip History with airplane mode / quota error → "COULD NOT LOAD TRIPS" with
   RETRY, not "NO TRIPS YET".
6. You screen → distance matches the km/mi setting.

---

## 9. Where things live

| Concern | File |
| --- | --- |
| Trip FSM, save, stop outcomes | `lib/features/trip_recording/viewmodel/trip_recording_viewmodel.dart` |
| SQLite + migrations | `lib/features/trip_recording/repository/trip_repository.dart` |
| Dashboard data + error/empty states | `lib/ui/dashboard/dashboard_overview.dart`, `dashboard_screen.dart` |
| Live drive UI | `lib/features/live_drive/presentation/live_drive_screen.dart` |
| Leaderboard | `lib/features/leaderboards/viewmodel/leaderboard_viewmodel.dart` |
| Trip history | `lib/features/trip_history/viewmodel/trip_history_viewmodel.dart`, `lib/ui/trip_history_screen/trip_history_screen.dart` |
| Routes / auth gating | `lib/routing/app_router.dart` |
| Notifications | `lib/services/notification_service/notification_service.dart`, `lib/core/notifications/smart_notification_engine.dart` |
| Test route | `ios/Runner/triprank_test_drive.gpx` |

---

## 10. Security review (2026-12-01)

Reviewed: tracked secrets, full git history, Firestore/Storage rules, Cloud
Functions auth, Android manifest, iOS ATS, transport, PII logging.

**No breach found.** Specifically:

- No private keys, AWS keys, Stripe keys, GitHub tokens or hardcoded passwords
  in the working tree **or anywhere in git history** (scanned every commit).
- `android/key.properties`, `android/app/upload-keystore.jks` and
  `functions/.env` are git-ignored and were **never** committed.
- `firestore.rules`: deny-by-default catch-all; no `allow if true`. Premium
  grants, Play subscription state and raw purchase tokens are server-write-only
  (`allow write: if false`), so a client cannot grant itself premium. Live
  location is readable only by accepted, non-blocked friends; abuse reports are
  write-only.
- `storage.rules`: per-user trip routes and avatars, owner-only, 5 MB + image
  MIME cap, deny-by-default catch-all.
- `revenueCatWebhook` verifies a bearer token from Secret Manager; all callable
  functions reject unauthenticated callers; `requireAdmin` compares against a
  server-side email.
- No `http://` endpoints, no ATS exceptions, no `usesCleartextTraffic`, no
  `debuggable` builds.
- No tokens/passwords/emails/coordinates written to logs.

### Recommended hardening (not urgent, not done)
1. **Restrict the Firebase API keys** (`lib/firebase_options.dart`,
   `GoogleService-Info.plist`, `google-services.json`) in Google Cloud Console
   to the app's bundle ID / package + SHA-1. They are public client keys by
   design, so this is the only thing that stops someone reusing them from
   another app. Do this in the **new** Firebase project after the migration.
2. **Enable App Check enforcement** on the callables (`enforceAppCheck: true`
   in `functions/index.js` `options`). Auth is already required, so this is
   defence in depth against stolen ID tokens / scripted abuse.
3. **`android:allowBackup="false"`** in `AndroidManifest.xml`. It currently
   defaults to `true`, which lets `adb backup` pull the local SQLite trip
   history (routes = home/work locations).
4. Rotate the RevenueCat **public** SDK key only if you consider it sensitive;
   it is designed to be shipped in the app.

### One thing to double-check outside the repo
Google Play / App Store signing credentials and the `PLAY_SERVICE_ACCOUNT_KEY`
live in Secret Manager, not here — confirm they belong to the account you are
migrating to, otherwise subscription verification will keep talking to the old
project.
