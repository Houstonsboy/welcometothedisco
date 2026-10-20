# Privacy Policy: Welcome to the Disco

> **DRAFT. Not legal advice. Review before publishing.** This draft was written from what the app's
> code actually does (as of October 2026). Items marked **[REVIEW]** need a decision or a fact only you
> have. Re-check it whenever the app starts collecting something new. Once hosted, set
> `SupportConfig.privacyPolicyUrl` (lib/config/support_config.dart) and use the same URL in the
> App Store and Google Play listings.

**Effective date:** [REVIEW: date you publish]
**Who we are:** Welcome to the Disco ("the app", "we") is operated by [REVIEW: your name or company,
and country]. Contact: **giftgichuhi4138+jukebox@gmail.com**

## What we collect, and why

| Data | Where it comes from | Why |
|---|---|---|
| **Email address** | You, at sign-up (email/password or Google Sign-In) | To create your account and let you sign in. Stored by Firebase Authentication; it is **not** shown to other users. |
| **Profile**: username, bio, chosen avatar, favourite albums | You | Shown to other signed-in users on your profile. |
| **Who you follow** | Your follow actions | Shown on your profile ("friends") and used to notify the people you follow about your posts and battles. |
| **Your content**: versus battles, votes and vote comments, posts, mentions, remixes | You | The core of the app. Visible to other signed-in users. |
| **Notifications** you send (follows, invites, mentions) | Your actions | Delivered to the person concerned. |
| **Push notification token** | Your device, if you allow notifications | To send you notifications. Stored privately; only our servers read it. |
| **Reports and blocks** | You | Reports are sent to our support inbox for review. Your block list and hidden content are private to you and used to filter what you see and who can notify you. |
| **App integrity checks** (Firebase App Check: Play Integrity / App Attest) | Your device | To stop requests that don't come from the genuine app. |
| **Crash reports** (release versions only): the error and where it happened in the app, device model, OS and app version, and a random installation ID | Your device, when the app crashes | To find and fix crashes. Sent to Firebase Crashlytics. Not linked to your account. |

**Google Sign-In:** we receive your Google account's email and display name. The display name is only
used to pre-fill sign-up and isn't stored unless you choose it as your username.

**Spotify:** when you connect Spotify, the app signs in with Spotify directly on your device. Your
Spotify access tokens stay **on your device** (in the system's secure storage) and are not sent to our
servers. The app uses them to search music, show artwork, read your playback state and top items, and
control playback on your Spotify devices. Track, album and artist names and artwork you put in a battle
or post become part of that content. We don't store your Spotify profile.

**On your device only:** a cached copy of your profile, your Spotify tokens, and an "onboarding
finished" flag.

**We do not** show ads, use analytics or tracking SDKs, sell your data, or share it with data brokers.
Crash reporting is used only to fix bugs.

## Who can see what

- **Other signed-in users** can see your profile (username, bio, avatar, favourite albums, who you
  follow), your battles, your votes and vote comments, and your posts.
- **Nobody else** can read your email, push token, block list or the reports you file.
- **People you block** can't send you notifications. Their content is hidden from you. They aren't told.

## Service providers

We use these companies to run the app. They process data on our behalf under their own terms:

- **Google Firebase** (Authentication, Cloud Firestore, Cloud Functions, Cloud Messaging, App Check,
  Crashlytics): stores and serves the app's data; sends push notifications; collects crash reports.
- **Google Sign-In**: if you choose it.
- **Spotify**: music data and playback, under your own Spotify account.
- **Email delivery** for content reports to our support inbox. [REVIEW: e.g. Gmail SMTP via the Firebase
  Trigger Email extension.]

[REVIEW: Firebase data location, e.g. the region of the `jukebox-996de` Firestore database. Data may
be processed in other countries by these providers.]

## How long we keep it, and deleting your account

You can delete your account at any time in the app (**Profile → Delete account**). That permanently
deletes your account, profile, the battles you created (and the votes on them), your votes, your posts,
notifications you sent, and your push token, and removes you from other users' follow lists. Battles you
joined as a collaborator stay (other people voted on them), with your name removed.

Reports you filed are kept as long as needed to handle them and keep the community safe.
[REVIEW: a maximum, e.g. 12 months.] Otherwise we keep your data until you delete your account.

## Your choices and rights

- **Edit** your profile in the app at any time.
- **Delete** your account in the app (see above).
- **Disconnect Spotify** on the app's Spotify player screen, or remove the app's access in your Spotify
  account settings.
- **Turn off notifications** in your device settings.
- For a copy of your data, or any other privacy request, email
  **giftgichuhi4138+jukebox@gmail.com**. [REVIEW: depending on where you and your users are, e.g.
  the EU/UK GDPR or Kenya's Data Protection Act 2019, users may have further rights, such as
  objecting to or restricting processing, and complaining to a regulator. Name the ones that apply.]

## Children

The app is not intended for children under [REVIEW: 13, or 16 in the EU / your chosen minimum age].
We don't knowingly collect their data; contact us and we'll delete it.

## Security

Data is sent over encrypted connections. Access to it is controlled by Firebase security rules: for
example, your email and push token can't be read by other users. Spotify tokens and the cached profile
are kept in your device's secure storage. No system is perfectly secure, but we'll tell you if a breach
affects your data where the law requires.

## Changes

If we change this policy, we'll update the effective date above and, for significant changes, tell
you in the app.

## Contact

**giftgichuhi4138+jukebox@gmail.com**
