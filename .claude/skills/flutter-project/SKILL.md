---
name: flutter-project
description: Use whenever changing Flutter/Dart code in this project, especially widgets, Riverpod providers, routes, async flows, platform integrations, tests, or dependencies; preserve TripPulse architecture and verify the touched behavior.
---

# Flutter Project Workflow

1. Inspect the target feature, its providers/services/routes, nearby tests, and the current diff before editing.
2. Follow the existing Riverpod patterns and feature layout. Do not introduce Bloc, another state manager, or a new navigation system without a documented reason.
3. Keep domain/application behavior out of UI widgets where practical. Handle loading, error, cancellation, disposal, `BuildContext` across awaits, and app lifecycle explicitly.
4. Reuse existing theme tokens, widgets, assets, and navigation conventions. For UI work also use `frontend-design` and, for motion, `flutter-animation`.
5. Avoid packages unless the native SDK or an existing dependency cannot solve the problem; explain any new dependency.
6. Add or update the smallest useful regression/widget/unit test before declaring a behavior change complete.
7. Format touched Dart files, run `flutter analyze`, run targeted tests, then broaden verification when the risk justifies it.
8. Review the diff for accidental generated files, platform drift, unnecessary rebuilds, accessibility issues, and unrelated changes.

If a command cannot run because a device, credential, emulator, or external service is unavailable, report that limitation instead of guessing.
