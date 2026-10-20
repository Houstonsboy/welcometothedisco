# Launch checklist: what's left before Google Play / App Store / Spotify production

Consolidates [firebase.md](./firebase.md) and [spotify-api.md](./spotify-api.md)'s existing checklists
with the gaps found in notifications, legal/compliance, security, and testing. Grounded in what's
actually in this repo as of 2026-10-16 — re-verify anything store-policy-related against the live docs
before relying on it, policies move.

## 1. Push notifications (current focus)

**Working today:** FCM token save/refresh/clear wired to `users/{uid}.fcm_token`
(`lib/notification/notification_service.dart`), `sendFriendNotification` Cloud Function batches
`sendEachForMulticast` in chunks of 500, Android `POST_NOTIFICATIONS` permission is declared and
requested at runtime, APNs `aps.sound` / Android high-priority config is set in the function payload.

- [ ] **iOS push will not work at all yet.** No `GoogleService-Info.plist` anywhere in `ios/`, no
      `.entitlements` file (Push Notifications capability + `remote-notification` background mode never
      enabled in Xcode), and no APNs Auth Key uploaded under Firebase Console → Project Settings → Cloud
      Messaging. All three are required together — missing any one means FCM sends succeed server-side
      but nothing arrives on an iOS device.
- [ ] **Foreground notifications show nothing on Android.** `notification_service.dart`'s
      `FirebaseMessaging.onMessage` handler only `debugPrint`s (line ~47) — FCM auto-displays a
      notification when the app is backgrounded/terminated, but while the app is open in the foreground
      nothing is shown. `flutter_local_notifications` isn't in `pubspec.yaml` at all. Needs adding if you
      want a foreground banner.
- [ ] **Tapping a notification does nothing.** Both `onMessageOpenedApp` and the cold-start
      `getInitialMessage()` path are TODO stubs (notification_service.dart ~line 54 and ~63) — no
      navigation based on `message.data['type']`/`['id']`.
- [ ] **Security gap — any signed-in user can spam/phish any other user via push.**
      `firestore.rules`' `users/{userId}` rule allows `read` to any authenticated user (not just the
      owner or their friends), which exposes every user's `fcm_token` field. `sendFriendNotification`
      (functions/index.js) only checks `request.auth` exists — it never verifies the caller is actually
      friends with (or has any relation to) the token owners, or that the tokens passed in belong to
      friends at all. Today: any authenticated client can read arbitrary users' tokens off their profile
      docs, then call the function directly with those tokens plus any `title`/`body`/`data` it wants.
      Fix before shipping notifications broadly — either verify the friend relationship server-side
      before sending, or stop exposing raw tokens to arbitrary readers (move `fcm_token` to a
      Cloud-Function-only location, or gate with App Check / a server-side friends check).
- [ ] **Stale tokens never get cleaned up.** The function logs failed sends (`resp.error?.code`) but
      doesn't delete tokens that come back `messaging/registration-token-not-registered` — dead tokens
      accumulate in `users/{uid}.fcm_token` forever (not a correctness bug since it's one token per user,
      but worth wiring into the uninstall/token-rotation case eventually).
- [ ] No explicit Android notification channel ID is set in the FCM payload (`android.notification` in
      functions/index.js) — falls back to the default channel, fine for a single notification type but
      no per-category control (e.g. muting "new post" separately from "friend request").

## 2. Google Play Store

See [firebase.md §2](./firebase.md#2-go-live-checklist--concrete-issues-found-in-this-repo) for the full
list with context; summarized + a few additions here:

- [ ] Release signing: `android/app/build.gradle` still has `release { signingConfig =
      signingConfigs.debug }` — no real upload keystore / `key.properties` found in the repo.
- [x] `applicationId` renamed to `com.jukebox.welcometothedisco`, with a regenerated
      `google-services.json`. Add the release and Play App Signing SHA-1/256 to that Firebase app
      once they exist.
- [ ] Google Sign-In needs the **release** SHA-1/SHA-256 fingerprint registered in Firebase (debug
      fingerprint is presumably already there; production build will `DEVELOPER_ERROR` without it).
- [ ] **No in-app account deletion flow** (grepped `lib/` — nothing). Google Play policy requires apps
      that support account creation to also support in-app account + data deletion, plus a reachable
      web request path if the in-app path isn't available for some reason — this gates the **Data Safety
      form**, which gates the production listing.
- [ ] Privacy policy: drafted in `docs/privacy-policy.md` (fill in the **[REVIEW]** items), then host
      it and set `SupportConfig.privacyPolicyUrl` so the in-app link appears. The same URL is needed
      for the Data Safety section, the Google Sign-In OAuth consent screen, and Spotify's Developer
      Policy.
- [ ] Google OAuth consent screen: confirm branding (app name/logo/support email/privacy link) is set
      and publishing status is "In production," not "Testing."
- [ ] **New personal Play Console accounts must run a closed test with ≥20 testers for 14 continuous
      days** before Google allows a production release — build this lead time into the plan now, it's
      not something you can skip by being ready early.
- [ ] Confirm the **Blaze plan** is active on the `jukebox-996de` Firebase project — Spark cannot deploy
      Cloud Functions at all, which would silently break `sendFriendNotification` in production.
- [ ] **App Check: wired up, not yet enforced.** The app activates App Check (Play Integrity /
      App Attest; debug provider in debug builds) and `sendFriendNotification` can require it.
      To turn it on:
      1. Firebase console → App Check → register the Android app with **Play Integrity** (needs the
         app's SHA-256 signing fingerprints, incl. Play App Signing) and the iOS app with
         **App Attest** (needs your Apple Team ID).
      2. Run a debug build once per test device, copy the debug token it logs, and add it under
         App Check → Manage debug tokens.
      3. Watch App Check → APIs → Cloud Firestore / Cloud Functions metrics until nearly all
         requests show as verified (i.e. the released app is sending tokens).
      4. Enforce: set `ENFORCE_APP_CHECK=true` in `functions/.env` and redeploy functions; click
         **Enforce** for Cloud Firestore in the console. Old app builds without App Check stop
         working at that point.
- [x] `compileSdkVersion`/`targetSdkVersion` already at 36 — satisfies Play's Android 16 target
      requirement, nothing to do unless a future Flutter upgrade regresses it.
- [ ] Adaptive icon isn't explicitly configured in `flutter_launcher_icons` (no
      `adaptive_icon_background`/`adaptive_icon_foreground` set in `pubspec.yaml`) — will still produce a
      usable icon, just not a true Android 8+ adaptive icon (no separate safe-zone layering).

## 3. iOS App Store (if shipping both platforms)

- [ ] No `GoogleService-Info.plist` — Firebase won't initialize correctly on iOS without it.
- [ ] No Push Notifications entitlement / `.entitlements` file (see §1).
- [x] Bundle ID renamed to `com.jukebox.welcometothedisco` (new `GoogleService-Info.plist` and Google
      Sign-In client in `Info.plist`). Still needed: an App ID with Push Notifications in the Apple
      developer portal for this bundle ID.
- [ ] **Sign in with Apple is required** (App Store Guideline 4.8) because the app offers Google Sign-In
      as an account option — there's no Apple Sign-In code anywhere in `lib/authentication/` or
      `auth_service.dart` today. This is close to certain to be an App Review rejection reason without it.

## 4. Spotify

See [spotify-api.md](./spotify-api.md) for full detail; key open items:

- [ ] **Development Mode caps the app at 25 authorized users** (owner + 24 allowlisted by email in the
      Spotify Dashboard) — Extended Quota Mode's published bar (registered business, launched service,
      250K+ MAU) makes it very unlikely to qualify pre-launch. Plan the initial rollout as a small closed
      beta sized to this cap, not around requesting more quota.
- [ ] `spotify_api.dart` has no `429` / `Retry-After` handling — fine at current scale, worth adding
      before opening past the 25-user cap.
- [x] Dead `exchangeSpotifyCode` callable removed from `functions/index.js` (the app exchanges the PKCE
      code directly with Spotify). Remove the deployed copy with
      `firebase functions:delete exchangeSpotifyCode` and drop `SPOTIFY_CLIENT_SECRET` from `functions/.env`.
- [ ] **Premium-required messaging was removed, not fixed, by the recent free-tier work.** Commits
      `f4cb90c` ("free spotify users can banjo") and `100b1c8` ("free spotify users can tango") deleted
      `lib/services/playback_gate.dart` (133 lines) and the `PlaybackResult.premiumRequired` /
      `SpotifyUser.isPremium` distinction from `spotify_api.dart`, collapsing playback calls down to a
      plain `bool`. Spotify's API still rejects `/me/player/play` etc. with `403 PREMIUM_REQUIRED` for
      free-tier accounts (this app only does remote-control via Spotify Connect, not in-app streaming —
      see spotify-api.md §1) — the app just no longer distinguishes that from "no active device" or any
      other failure. Worth a product decision: either restore a clear "this needs Spotify Premium"
      message for free-tier users hitting playback, or confirm the intent was to silently no-op instead.
- [ ] Confirm attribution: Spotify's Developer Policy requires a link back to the Spotify entity
      wherever track/album/artist metadata or cover art is shown (`Ranking/`, `versus/` screens).

## 5. Legal / compliance

- [ ] Privacy policy drafted (`docs/privacy-policy.md`); host it and set the in-app URL (see §2).
- [x] Report content / block users (App Store 1.2, Play UGC policy): Report + Block in the ⋮ menu on
      posts, battles and profiles; reports are emailed to support. Install the **Trigger Email**
      extension (`firebase ext:install firebase/firestore-send-email`, collection `mail`) so the emails
      actually send; reports are stored in `reports` either way.
- [x] Contact support link on the profile screen (`SupportConfig.supportEmail`).
- [ ] Crashlytics on iOS: on a Mac, add the Crashlytics dSYM upload build phase (re-running
      `flutterfire configure` with Crashlytics in pubspec adds it), or native iOS crashes won't
      symbolicate. Dart symbols are uploaded by `scripts/build_release.sh`.
- [ ] Data Safety / App privacy: declare **crash logs** (not linked to the user, app functionality).
- [ ] No Terms of Service.
- [x] In-app account deletion (Profile → Delete account, `deleteAccount` function).

## 6. Testing

- [ ] `test/` has two files: the untouched Flutter-template `widget_test.dart` (smoke test only) and
      `pair_utils_test.dart`. No coverage of auth, versus/voting flows, notification logic, or Firestore
      rules (rules can be tested with the Firebase emulator + `@firebase/rules-unit-testing`, not set up
      here).
- [ ] No CI workflow found (`.github/workflows` doesn't exist) — `flutter analyze`/`flutter test` aren't
      gating anything on push today.
