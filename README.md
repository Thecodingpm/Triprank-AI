# TripRank: Driver Score & Trips

TripRank is a Flutter app for iOS and Android that helps drivers record trips, review driving patterns, and follow their progress. It uses GPS and motion sensors to capture drives and provides route playback, trip analytics, personalized scores, and optional social features.

[View TripRank on Google Play](https://play.google.com/store/apps/details?id=com.trippulse.triprank)

## Features

- Manual and automatic trip recording
- Route replay and trip analytics
- Driving scores and progress history
- Friend features and leaderboards
- Account sign-in and subscription support

## Tech stack

- Flutter and Dart
- Firebase Authentication, Firestore, Storage, Remote Config, Analytics, Crashlytics, App Check, and Cloud Messaging
- Firebase Functions for server-side integrations
- A Cloudflare Worker for selected authenticated backend operations
- Mapbox and device location/motion APIs

## Run locally

1. Install Flutter and the platform tooling for the device you want to run.
2. Clone this repository and install packages:

   ```sh
   flutter pub get
   ```

3. Configure the Android and iOS Firebase app settings for your development project. Configure server credentials in the relevant hosting provider; never commit service-account keys, signing credentials, or private API secrets.
4. Start the app:

   ```sh
   flutter run
   ```

Some cloud-backed features require the Firebase Functions and Cloudflare Worker to be configured for the same development environment.

## Repository layout

- `lib/` — Flutter application
- `test/` — Dart and Flutter tests
- `functions/` — Firebase Functions
- `cloudflare/triprank-backend/` — Cloudflare Worker backend
- `firestore.rules`, `storage.rules` — Firebase access rules
- `docs/` — product, data-model, and operational documentation

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE).
