---
name: release-check
description: Use when asked whether TripPulse is ready for release, before a mobile build or store submission, or after release-critical changes; run a non-destructive Flutter/Firebase readiness review and clearly separate verified results from manual checks.
---

# Release Check

Do not publish, submit, rotate credentials, change production Firebase state, or alter signing configuration without explicit permission.

1. Inspect `git status`, version/build numbers, current branch, and recent diff. Preserve unrelated work.
2. Run `dart format` on touched Dart files where needed, `flutter analyze`, targeted tests, and broader `flutter test` when scope warrants it.
3. Check Android and iOS release configuration, permissions, icons/splash, deep links, logging/debug flags, crash handling, analytics, notifications, subscriptions/paywall behavior, and environment/Firebase configuration.
4. Check rules/indexes/Functions when backend or data behavior changed. Confirm no credentials, signing files, service-account JSON, or local secrets are staged.
5. Build or install only when requested or needed for the stated claim. For physical-device validation, use the established Flutter release-mode workflow; do not route routine work through the Xcode GUI.

Report: passed commands, failed commands, not-run checks and why, manual checks still required, and release-blocking findings by severity.
