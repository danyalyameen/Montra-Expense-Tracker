# Release checklist (Google Play first)

Work top to bottom. Anything marked **you** needs the owner's accounts or
decisions; the rest is already done in the code.

## 1. Identity (you)

- [x] App name **Tilly**, by **DevNest Lab LLC** (`lib/core/config/brand.dart`,
      `strings.xml`, `Info.plist`).
- [x] Package name **`com.devnestlab.tilly`** (Android and iOS). It can never
      change after the first upload.
- [ ] Trademark search for "Tilly" in classes 9 and 36: USPTO, UKIPO, EUIPO.
- [ ] App icon (`flutter_launcher_icons` or replace `mipmap-*`).
- [ ] Publish the privacy policy (`docs/privacy-policy.md`) at
      `https://devnestlab.com/tilly/privacy` and terms at
      `https://devnestlab.com/tilly/terms`, and create the mailbox
      `support@devnestlab.com` (or change them in `Brand`).

## 2. Services (you, see `docs/backend.md`)

- [ ] Supabase project, migrations pushed, email code template, custom SMTP.
- [ ] Cloudflare R2 bucket and token.
- [ ] Play subscriptions `pro_monthly` and `pro_yearly`, RevenueCat
      entitlement `pro`, current offering with Monthly and Annual.
- [ ] Supabase secrets set and the four Edge Functions deployed.
- [ ] RevenueCat webhook pointing at `revenuecat-webhook`.
- [ ] Sentry and PostHog projects.
- [ ] `env/prod.json` filled in from `env/prod.example.json`.

## 3. Signing (you)

- [ ] Create an upload keystore and keep two backups outside the repo:

      ```bash
      keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
      ```

- [ ] Copy `android/key.properties.example` to `android/key.properties`
      (git-ignored) and fill it in.
- [ ] Enrol in Play App Signing when creating the app.

## 4. Build

```bash
flutter build appbundle --release --dart-define-from-file=env/prod.json --obfuscate --split-debug-info=build/symbols
```

- [ ] Keep `build/symbols` for each release (needed to read crash stack
      traces), or upload them to Sentry with `sentry_dart_plugin`.
- [ ] Bump `version:` in `pubspec.yaml` for every upload (`1.0.0+1`, then
      `1.0.1+2`...). The number after `+` must always go up.

Already done in the code: release `INTERNET` permission, compile SDK 37,
AppCompat theme for the biometric prompt, no exact-alarm permission,
notification permission asked only when reminders are turned on.

## 5. Test before upload

- [ ] `flutter analyze` and `flutter test` pass (CI does this on each push).
- [ ] Emulator workflow green (Pixel 6 / Android 15 and small phone /
      Android 10 with dark mode and the largest text).
- [ ] On a real mid-range Android phone in release mode: scrolling and the
      liquid glass stay smooth, the add menu animation, the app lock,
      reminders arrive, receipt camera works.
- [ ] End-to-end Pro check in `docs/backend.md` §6 with a license tester.
- [ ] Optional: AI testers on many devices (`docs/testing/agent-testers.md`).

## 6. Play Console listing (you)

- [ ] Internal testing track first, then closed testing. New personal
      developer accounts need a closed test with at least 12 testers for
      14 days before production access.
- [ ] Store listing: short and full description, at least 2 phone
      screenshots (render with `tool/screenshots`), feature graphic
      1024×500, icon 512×512.
- [ ] Category: Finance. Content rating questionnaire. Target audience:
      18+ (simplest for a finance app). No ads.
- [ ] Finance apps declaration: this is a personal budgeting app, not a
      loan, banking or crypto app.
- [ ] Data safety form: answers below.
- [ ] Account deletion: the in-app path is Profile → Cloud sync → Delete
      account. Play also asks for a web link where users can request
      deletion; a page that says "email [support email] from the account's
      address" is enough.

- [ ] Automatic tracking uses a notification listener. Play has no
      declaration form for it, but the in-app disclosure (Profile →
      Automatic tracking → "How it works") must stay before the system
      screen, and the store listing should mention the feature. Data read
      by it stays on the phone, so it is not "collected" in Data safety.
- [ ] Test it on a real phone with the bank apps you use (Monzo, Revolut,
      etc.): each bank words its notifications differently.

- [ ] Push notifications: Firebase project, `FIREBASE_*` values in
      `env/prod.json`, `FCM_SERVICE_ACCOUNT` secret, `push` function deployed
      (`docs/backend.md` §5b). Data safety: "Device or other IDs" (push
      token), collected, not shared, for app functionality.
- [ ] Friend invite links: host `docs/web/tilly/invite/index.html` at
      `https://devnestlab.com/tilly/invite/` (route `/tilly/invite/*` to it)
      and `docs/web/.well-known/assetlinks.json` at
      `https://devnestlab.com/.well-known/assetlinks.json`, with the SHA-256
      of the app signing key from Play Console → Setup → App signing. Then
      links open Tilly directly; new people go to Play with the invite.
- [ ] Camera: used only to scan QR codes (bills, invoices, friends' codes).
      Nothing from the camera is stored or sent.

## Data safety answers

Data collected or shared, as Play defines it (data that only stays on the
phone does not count):

| Play data type | Collected | Shared | Optional | Purpose |
|---|---|---|---|---|
| Personal info → Email address | Yes | No | Yes, only with cloud sync | Account management, app functionality |
| Financial info → Purchase history | Yes | No | Yes, only with Pro | App functionality |
| Financial info → Other financial info (synced records) | Yes | No | Yes, only with cloud sync | App functionality |
| Photos and videos → Photos (receipts) | Yes | No | Yes, only with cloud sync | App functionality |
| Financial info → Other financial info (merchant names, Smart categories) | Yes | No | Yes, only if the user turns it on | App functionality |
| Personal info → Name; Social → friends (Friends feature) | Yes | No (shown only to friends the user adds) | Yes, only with Friends | App functionality |
| App activity → App interactions | Yes | No | Yes, only if the user accepts on first launch | Analytics |
| App info and performance → Crash logs, Diagnostics | Yes | No | No | Analytics (app stability) |
| Device or other IDs (random analytics and purchase IDs) | Yes | No | No | Analytics, app functionality |

- Processors acting for you (Supabase, Cloudflare, RevenueCat, Sentry,
  PostHog) do not count as "shared".
- Data is encrypted in transit: **Yes**.
- Users can request that data is deleted: **Yes** (in the app and by email).

## 7. After launch

- [ ] Watch Sentry for new crashes on the first days of each rollout; use a
      staged rollout (10% → 50% → 100%).
- [ ] PostHog funnels: first transaction, paywall to purchase, sign-in to
      first sync.
- [ ] RevenueCat dashboard for trials, conversions and refunds.

## Free and Pro

| | Free | Pro ($4.99/month, $49.99/year, no trial) |
|---|---|---|
| Transactions, wallets, categories, recurring, reminders, daily review, CSV, app lock | Unlimited | Unlimited |
| Automatic tracking | 1 bank app | Every bank app |
| Budgets | 2 a month | Unlimited |
| Goals, debts | 1 each | Unlimited |
| Reports | This month | Any month |
| Cloud sync, receipts in the cloud | No | Yes |

Limits live in `FreeLimits` (`lib/features/pro/presentation/pro_gate.dart`).

## Decisions still open

- iOS launch: the code is ready for it (Face ID, camera and photo strings
  in `Info.plist`), but App Store products, an Apple RevenueCat key and an
  App Store review are still needed.
