# Expense Tracker (working title)

A local-first personal finance app built with Flutter. The free plan keeps
everything on the device with no account needed. The Pro plan ($4.99/month or
$49.99/year) adds secure cloud sync.

> The final product name is not chosen yet. Brand strings live in
> `lib/core/config/brand.dart`, `android/app/src/main/res/values/strings.xml`
> and `ios/Runner/Info.plist`.

## Features

- Home dashboard: balance, monthly income and expense, safe to spend
  today, upcoming payments, recent transactions, privacy mode
- Add, edit, delete and "add again" income, expenses and transfers, with
  date, receipt photo and one-tap recent categories, behind a liquid add
  menu; app icon shortcuts for Add expense / income / transfer
- Transactions by month with filter, sort and search across all months
- Planning: monthly budgets, savings goals, debts (lent and borrowed) and
  recurring payments; subscriptions are recorded on the exact day they
  renew, with free-trial warnings, price-rise tracking, cancel and resume
- Financial report: net cash flow and savings rate, six-month cash flow,
  spending by category, spending pace, end-of-month forecast
- Reminders: bills the evening before and the morning they are due,
  renewals, free trials 3 days and 1 day before they charge
- Your own categories; wallets; 153 currencies picked from the SIM/region
- Privacy: everything stays on the phone (free plan), optional app lock
  with fingerprint, face or phone PIN, no bank login
- Back up and restore everything in one file; export to CSV
- Pro ($4.99/month or $49.99/year): cloud sync across devices with email
  sign-in (no password), receipt photos in the cloud, works offline and
  syncs when back online; delete the account from the app

## Stack

| Concern | Choice |
|---|---|
| UI | Flutter 3.50, custom glass design system (`lib/core/design_system`) |
| State | `flutter_bloc` (Cubit by default, Bloc for event-heavy flows) |
| Navigation | `go_router` with a stateful shell (one stack per tab) |
| DI | `get_it` for app-wide singletons |
| Local data | Drift / SQLite, the source of truth for all users |
| Cloud sync, Pro only | Supabase (email-code Auth, Postgres with Row Level Security, Edge Functions) |
| Receipt photos, Pro only | Cloudflare R2 via presigned URLs from a Supabase Edge Function |
| Payments | Google Play Billing through RevenueCat, server-side entitlement via webhook |
| Observability | Sentry (errors, no personal data), PostHog (anonymous funnels, opt-out) |

## Project structure

```
lib/
  app/            bootstrap, DI, router, root widget
  core/
    config/       build-time config and brand strings
    design_system/ tokens (colors, type, spacing), theme, icons, components
    money/        exact Money/Currency types (integer minor units)
    observability/ error reporter and analytics interfaces
    responsive/   window size classes and layout helpers
  features/
    <feature>/
      data/         repositories, data sources (added per feature)
      domain/       entities, business rules
      presentation/ pages, widgets, cubits/blocs
test/             mirrors lib/
```

## Running

```bash
cp env/dev.example.json env/dev.json   # fill in keys as services are added
flutter pub get
flutter run --dart-define-from-file=env/dev.json
```

Only publishable client keys go in `env/*.json` (they ship inside the app).
Real secrets live in Supabase Edge Function secrets. Setting up Supabase,
R2, RevenueCat, Sentry and PostHog: `docs/backend.md`. Shipping:
`docs/release-checklist.md`. Privacy policy draft: `docs/privacy-policy.md`.

## Quality checks

```bash
dart format lib test
flutter analyze
flutter test
```

Server code (Edge Functions and SQL with RLS) has its own tests, which need
no Supabase account: see the end of `docs/backend.md`.

CI (`.github/workflows/ci.yml`) runs formatting, analysis and tests, the
server tests, then builds a debug APK on every push. The Emulator workflow
(`.github/workflows/emulator.yml`) runs `integration_test/` on Android
emulators with screenshots. AI testers on many phones:
`docs/testing/agent-testers.md`.

Render screens to PNG for design review (no device needed):

```bash
flutter test tool/screenshots/render_screenshots_test.dart --dart-define=SCREENSHOT_DIR=build/screenshots
```

## Currencies

The user's currency is picked automatically from their country (SIM country
on Android, the Region setting on iOS, then the device locale) and can be
changed in Settings. Currency names, decimals and the country-to-currency map
are generated from Unicode CLDR into `lib/core/money/currency_data.dart`;
see `tool/generate_currency_data.dart` to regenerate. Where the symbol goes
(`€1,234.50` vs `1.234,50 €`) follows the user's locale.

## Release signing

Copy `android/key.properties.example` to `android/key.properties` (git-ignored)
and point it at your upload keystore. Without it, release builds fall back to
debug signing, which Play rejects.

## Roadmap

- [x] Phase 0: foundation (Flutter 3.50, architecture, lints, tests, CI)
- [x] Phase 1: glass design system and responsive components
- [x] Phase 2: local database (Drift) and repositories
- [x] Phase 3: all screens on Bloc/Cubit, planning, reports, reminders,
      subscriptions, search, edit, receipts, categories, backup, app lock
- [x] Phase 4: Pro cloud sync (Supabase, R2)
- [x] Phase 5: payments (RevenueCat), paywall, entitlement webhooks
- [x] Phase 6: launch hardening (Sentry, PostHog, account deletion)
- [ ] Launch: name, package ID, services and Play listing
      (`docs/release-checklist.md`)
