# TripRank Firebase data model

## Identity rule

The Firebase Authentication UID is the permanent owner key for profile data,
trips, username reservations, and RevenueCat. Email is metadata only and must
never be used as a document ID or authorization key because it can change.

## Firestore

```text
users/{uid}
  schemaVersion: 2
  account:
    uid: string
    email: string|null
    isAnonymous: bool
    providerIds: string[]
  displayName: string
  displayNameLower: string
  avatarId: string
  city/state/country/countryCode/region: string
  vehicle: map
  mapPin: map
  setupDone: bool
  createdAt/updatedAt/lastSeenAt: timestamp

users/{uid}/trips/{tripId}
  userId: uid
  id: tripId
  schemaVersion: number
  routeStoragePath: string
  trip metadata...

usernames/{normalizedName}
  userId: uid

premium_grants/{uid}
  server-written grant data only
```

Route coordinate payloads live in Firebase Storage at
`users/{uid}/trips/{tripId}/route.polyline`. Firestore stores only metadata and
the storage path.

## Compatibility

Version 2 keeps the existing flat profile fields so installed older clients do
not break. `ensureAccountDocument()` upgrades the account document at login or
startup without deleting unknown or legacy fields.
