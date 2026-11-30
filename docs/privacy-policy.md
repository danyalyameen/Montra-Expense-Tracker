# Privacy policy (draft)

> Draft for the app's public privacy page. Before publishing: fill in the
> bracketed parts, have it reviewed for the countries you launch in, then
> point `Brand.privacyUrl` (`lib/core/config/brand.dart`) and the Play
> Console listing at the published page.

**Tilly** by DevNest Lab LLC · Last updated: [date]

Tilly is a personal finance app. It works without an account, and on
the free plan your financial data never leaves your phone.

## What stays on your phone

Everything you enter: wallets, transactions, categories, budgets,
recurring payments, goals, debts, notes and receipt photos. It is stored
in the app's private storage. We cannot see it. You can lock the app with
your fingerprint, face or phone PIN.

**Automatic tracking (Android, optional).** If you turn it on and grant
notification access, Tilly reads notifications only from the bank and
payment apps you link, to record the amount, payee and balance in your
wallet. Notifications from every other app are ignored. This happens on
your phone; notification text is never sent to us or anyone else, and it
is deleted from the phone's queue as soon as the payment is recorded. You
can unlink an app or remove notification access in Android settings at any
time.

Bank statements you import (CSV, OFX, QFX, QIF) are read on your phone;
the file is never uploaded.

Backups and CSV exports are files you create and send wherever you choose
(Files, Drive, email). We never receive them.

## What we collect, and why

| Data | When | Why | Shared with |
|---|---|---|---|
| Crash reports: error, app version, device model and OS version | When the app crashes or hits an error | To fix bugs | Sentry (processor) |
| Anonymous usage: which screens and features are used, with a random ID. Never amounts, names, notes or emails | Only if you tap Accept when the app first opens; turn it off anytime in Profile → Usage analytics | To improve the app | PostHog (processor) |
| Purchase status: whether you have Pro and when it renews | When you buy or restore Pro | To give you Pro | Google Play, RevenueCat (processor) |
| Email address | Only if you turn on cloud sync (Pro) | To create your account and sign you in | Supabase (processor), our email provider |
| Your financial data and receipt photos | Only if you turn on cloud sync (Pro) | To keep your devices in sync and backed up | Supabase and Cloudflare R2 (processors) |
| Your name, friend code, friends, shared bills (title, total, who was there) and challenge percentages | Only if you use Friends (needs an account) | To split bills and run challenges with the friends you add | Supabase (processor) |
| A push token for this phone, and short messages for your friends' activity (names and bill titles, never amounts) | Only if you use Friends and allow notifications | To tell you about friend requests, shared bills, the wheel and challenges | Google Firebase Cloud Messaging (processor) |
| Shop and payer names (for example "Joe's Diner"), never amounts, dates or accounts | Only if you turn on Smart categories | To choose a category for places the app does not recognise | Google Gemini API (processor), through our server |

We do not sell your data, show ads, or use your data for advertising. We do
not connect to your bank. Payments are handled by Google Play; we never see
your card details.

## Cloud sync (Pro)

When you turn on cloud sync, your data is sent over encrypted connections
(HTTPS) to our database and stored there, encrypted at rest. Each account
can only read its own data. Receipt photos are stored in a private storage
bucket and are reachable only through short-lived links made for your
account.

## Keeping and deleting your data

- **On your phone**: uninstalling the app deletes everything on it.
- **In the cloud**: Profile → Cloud sync → Delete account deletes your
  account, synced data and receipt photos straight away. Your phone keeps
  its own copy.
- Deleting the account does not cancel a Google Play subscription. Cancel
  it in Google Play → Payments & subscriptions.
- Crash reports are kept for [90] days and anonymous usage data for [12]
  months.

You can also ask us to delete or export your data at support@devnestlab.com.

## Your rights

Depending on where you live (for example under the GDPR or CCPA), you can
ask to access, correct, export or delete your personal data, and object
to its processing. Contact support@devnestlab.com. You can also complain to your
local data protection authority.

## Children

The app is not directed at children under 13 [or the age required in your
country].

## Changes

If this policy changes, we will update the date above and, for important
changes, tell you in the app.

## Contact

DevNest Lab LLC, [address]. Email: support@devnestlab.com.
