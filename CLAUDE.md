# TripPulse AI

TripPulse AI is a Flutter mobile app for driving trips, analytics, social driving, and premium features.

## Stack

- Dart/Flutter with Riverpod (`flutter_riverpod`, generated providers where already used).
- `go_router` for navigation.
- Firebase Auth, Firestore, Storage, Remote Config, Analytics, Crashlytics, App Check, and Messaging.
- Node.js 22 Firebase Functions in `functions/`.
- Maps/location: Mapbox, `flutter_map`, geolocation, sensors, and platform integrations.

## Structure

- `lib/core/`: shared domain services and infrastructure.
- `lib/features/`: feature-oriented application code.
- `lib/services/`: cross-feature integrations and external services.
- `lib/routing/`: route configuration.
- `lib/ui/`: screens, theme, and reusable UI widgets.
- `test/`: Flutter/unit/widget/integration-oriented tests; `functions/test/`: backend tests.
- `firestore.rules`, `storage.rules`, and `firebase.json`: Firebase security/deployment configuration.

## Working rules

- Preserve the existing Riverpod/go_router architecture and reuse existing components before introducing abstractions or packages.
- Keep business logic out of widgets where practical, preserve null safety, and handle async lifecycle/error states explicitly.
- Inspect relevant code and tests before editing. Keep changes focused and do not modify unrelated uncommitted work.
- For Firebase changes, review rules, privilege boundaries, indexes, cost, retries/idempotency, and sensitive data handling.
- Do not expose service-account credentials, signing credentials, API keys, or environment secrets. Keep `android/key.properties`, keystores, and local secret files ignored.
- Routine device validation uses Flutter release mode when appropriate; do not use the Xcode GUI as the routine build workflow.

## Verification

Use the project's existing conventions and run the narrowest useful checks first. Typical checks are `dart format <touched-files>`, `flutter analyze`, targeted `flutter test <path>`, `flutter test`, and backend tests from `functions/` when relevant. For release readiness, use `/release-check`. Do not claim completion without fresh evidence.

Generated/build output and caches such as `build/`, `.dart_tool/`, `.firebase/`, Pods, and `.wrangler/` are normally noise unless directly relevant.
