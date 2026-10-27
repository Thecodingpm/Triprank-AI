# Google Play subscription verification — setup

This feature makes the backend (not the phone, and not just RevenueCat's
local SDK cache) the source of truth for Android Pro access. It verifies
subscriptions directly against the Google Play Developer API
(`purchases.subscriptionsv2.get`) and reacts to Real-time Developer
Notifications (RTDN) over Pub/Sub. RevenueCat still brokers every purchase —
this is an independent, additional check, not a replacement.

Code: `functions/index.js` (`verifyPlaySubscription`,
`playSubscriptionNotifications`, `verifyAndPersistPlaySubscription`),
`functions/domain.js` (`playSubscriptionAccess`, `extractPlaySubscription`,
`parsePlayRtdn`), `lib/core/premium/premium_service.dart`,
`lib/services/google_play/play_purchase_token_bridge.dart`,
`android/app/src/main/kotlin/com/trippulse/triprank/PlayBillingTokenPlugin.kt`.

## 1. Enable the Google Play Android Developer API

1. Open [Google Cloud Console](https://console.cloud.google.com/) and select
   the project linked to this Firebase project.
2. **APIs & Services → Library** → search **Google Play Android Developer
   API** → **Enable**.

## 2. Create a service account and grant Play Console access

1. **IAM & Admin → Service Accounts → Create Service Account**. Any name,
   e.g. `play-subscriptions-verifier`. No project-level IAM role is required
   here — access is granted inside Play Console instead.
2. Create a JSON key for it (**Keys → Add Key → Create new key → JSON**) and
   download it. Treat this file like a password — never commit it, never put
   it in app assets.
3. In [Play Console](https://play.google.com/console) → **Users and
   permissions** → **Invite new users** → paste the service account's email
   (`...@...iam.gserviceaccount.com`).
4. Grant it **Finance → View financial data** and **App access** for this
   app. It only needs read access to subscription data — do not grant
   release/publishing permissions.

## 3. Create the Pub/Sub topic for Real-time Developer Notifications

1. In Google Cloud Console → **Pub/Sub → Topics → Create topic**, e.g.
   `play-store-subscriptions` (this is the exact topic name
   `functions/index.js`'s `playSubscriptionNotifications` trigger listens
   on — keep them in sync if you rename it).
2. **IAM** on that topic → **Add principal** → principal
   `google-play-developer-notifications@system.gserviceaccount.com` → role
   **Pub/Sub Publisher**. This is the fixed Google-owned account Play uses to
   publish RTDN messages; without this grant, Play cannot publish to your
   topic.
3. Deploying `functions/index.js` (`firebase deploy --only functions`)
   creates this function's own Pub/Sub subscription on that topic
   automatically — nothing to create by hand. If RevenueCat (or anything
   else) already has its own subscription on the same topic, this one is
   independent and does not replace or interfere with it; a topic can fan
   out to any number of subscriptions.

## 4. Point Play Console at the topic and send a test notification

1. Play Console → your app → **Monetize → Monetization setup**.
2. Under **Real-time developer notifications**, paste the full topic name:
   `projects/<your-gcp-project-id>/topics/play-store-subscriptions`.
3. Click **Send test notification**. It arrives as
   `{"testNotification": {"version": "1.0"}}` — `handlePlayRtdnPayload`
   recognizes and no-ops it; check the function's logs for
   `[playSubscriptions] test notification received` to confirm delivery.

## 5. Store the service account key in Secret Manager

The backend reads it via `defineSecret('PLAY_SERVICE_ACCOUNT_KEY')`. Set it
once:

```bash
firebase functions:secrets:set PLAY_SERVICE_ACCOUNT_KEY
```

When prompted, paste the **entire contents** of the JSON key file downloaded
in step 2 (one line is fine — it's parsed with `JSON.parse`). Then deploy:

```bash
firebase deploy --only functions:verifyPlaySubscription,functions:playSubscriptionNotifications
```

Never commit the JSON key file itself, and delete the local copy once it's
in Secret Manager.

## 6. Turn on grace period and account hold

Per base plan, in Play Console → **Monetize → Products → Subscriptions** →
select the subscription → each base plan → **Renewals**:

- **Grace period**: on, with a duration you're comfortable with (this is
  what lets `SUBSCRIPTION_STATE_IN_GRACE_PERIOD` keep access while Play
  retries a failed renewal, including right after a free trial ends).
- **Account hold**: on. After the grace period, Play moves the subscription
  to `SUBSCRIPTION_STATE_ON_HOLD`, which this backend treats as access
  removed + a billing-issue flag until the user fixes payment in Google
  Play.

## How it fits together

1. The app purchases through RevenueCat as before (unchanged).
2. `PlayBillingTokenPlugin.kt` reads the purchase token straight from
   Android's Play Billing Library (a short-lived, read-only
   `queryPurchasesAsync` call — RevenueCat's SDK never exposes this token
   itself) and the Flutter app calls `verifyPlaySubscription` with it, on
   sign-in, app resume, and whenever RevenueCat's local entitlement changes.
3. The backend calls `purchases.subscriptionsv2.get` and writes the result
   to `play_subscriptions/{uid}` (client-readable) and
   `play_subscriptions_private/{uid}` / `play_purchase_tokens/{tokenHash}`
   (server-only).
4. `PremiumService` in the app trusts that server-verified record over the
   local RevenueCat SDK cache once one exists, falling back to the local
   state only before the first verification (e.g. right after install, or on
   iOS, where this whole pipeline is inactive).
5. RTDN pushes just trigger the same `subscriptionsv2.get` re-check — the
   notification itself is never trusted for *what* changed, only that
   *something* did.
