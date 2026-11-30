# Backend setup (Pro)

The free plan needs none of this: everything stays on the phone. These
services turn on Pro (payments, cloud sync, receipt photos in the cloud)
and error and usage reporting. Each one is optional. The app hides or
disables a feature whose key is missing, so a build with an empty
`env/*.json` works offline.

```
App ──publishable keys only──▶ Supabase (Auth + Postgres with RLS)
 │                                │
 │                                ├─ Edge Functions (hold the real secrets)
 │                                │    revenuecat-webhook, refresh-entitlement,
 │                                │    receipt-url, delete-account
 │                                └─▶ Cloudflare R2 (receipt photos, presigned URLs)
 ├──▶ RevenueCat ──▶ Google Play Billing
 ├──▶ Sentry (crashes, no personal data)
 └──▶ PostHog (anonymous funnels, only after the user accepts)
```

## Keys: where each one goes

| Key | Where | Secret? |
|---|---|---|
| `SUPABASE_URL` | `env/prod.json` | No |
| `SUPABASE_ANON_KEY` (the publishable key, `sb_publishable_…`) | `env/prod.json` | No, RLS protects data |
| `REVENUECAT_GOOGLE_API_KEY` (public SDK key, `goog_…`) | `env/prod.json` | No |
| `SENTRY_DSN` | `env/prod.json` | No |
| `POSTHOG_API_KEY` (`phc_…`), `POSTHOG_HOST` | `env/prod.json` | No |
| `REVENUECAT_WEBHOOK_SECRET` | Supabase secrets | **Yes** |
| `REVENUECAT_SECRET_API_KEY` (`sk_…`) | Supabase secrets | **Yes** |
| `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET` | Supabase secrets | **Yes** |
| `GEMINI_API_KEY` (Google AI Studio) | Supabase secrets | **Yes** |
| `GEMINI_MODEL` (optional, default `gemini-flash-latest`), `AI_DAILY_PER_IP` (default 30), `AI_DAILY_TOTAL` (default 2000) | Supabase secrets | No |
| Supabase service role key | Never copied anywhere: Edge Functions get it automatically | **Yes** |

`env/*.json` is git-ignored. Do not put a secret in it: everything in it
ships inside the app.

## 1. Supabase

1. Create a project (choose the region closest to most users).
2. **Project Settings → API**: copy the URL and the publishable key into
   `env/prod.json`.
3. **Authentication → Sign In / Providers → Email**: enabled, **Confirm
   email** on, minimum password length **8**.
4. **Authentication → Emails → Templates**: the app has no web links, so
   the emails show a 6-digit code. Paste the branded templates from
   `supabase/templates/`:

   | Template | Subject | Body |
   |---|---|---|
   | Confirm signup | `Confirm your Tilly account` | `supabase/templates/confirm-signup.html` |
   | Reset Password | `Reset your Tilly password` | `supabase/templates/reset-password.html` |

   They say the code expires in 1 hour, which is Supabase's default
   (Sign In / Providers → Email → Email OTP Expiration: 3600).

5. **Authentication → Emails → SMTP Settings**: set up your own SMTP
   (Resend, Postmark, Amazon SES...). Supabase's built-in sender is only
   for testing and allows a few emails an hour.
6. Apply the database schema and deploy the functions from your own
   terminal with the Supabase CLI:

   ```bash
   supabase login
   supabase link --project-ref <your-project-ref>
   supabase db push
   ```

   The migrations create `entitlements`, `revenuecat_events` and
   `sync_records`, all with Row Level Security: each user reads only their
   own rows, and only Pro users can write.

## 2. Cloudflare R2 (receipt photos)

1. **R2 → Create bucket**, for example `receipts`. Keep public access
   **off**: the app only uses short-lived presigned links.
2. **R2 → Manage API tokens → Create API token**: permission *Object Read
   & Write*, limited to that bucket. Note the access key ID, secret access
   key and your account ID.
3. No CORS rule is needed; only the mobile app uploads.

Photos are stored as `<user id>/<transaction id>.jpg`, so a user can only
ever reach their own folder, and deleting the account deletes the folder.

## 3. RevenueCat and Google Play

1. In Play Console, create the app and two subscriptions:
   `pro_monthly` ($4.99, monthly) and `pro_yearly` ($49.99, yearly).
   Play shows local prices; RevenueCat passes them to the paywall.
2. In RevenueCat, add the Play app (with its service account credentials)
   and import both products.
3. **Entitlements**: create `pro` and attach both products.
4. **Offerings**: in the *current* offering, add the monthly product as
   the **Monthly** package and the yearly product as the **Annual**
   package. The paywall reads exactly these two.
5. Copy the **public** Google SDK key (`goog_…`) to
   `REVENUECAT_GOOGLE_API_KEY` in `env/prod.json`.
6. Create a **secret API key** (v1, `sk_…`) for the server.
7. Make a long random webhook secret, for example `openssl rand -hex 32`.
8. **Integrations → Webhooks**: URL
   `https://<your-project-ref>.supabase.co/functions/v1/revenuecat-webhook`,
   Authorization header `Bearer <the webhook secret>`.

After sign-in the app calls `Purchases.logIn(<Supabase user id>)`, so Pro
follows the account to every phone signed in to it. A purchase made before
signing in moves to the account when the user signs in.

## 4. Secrets and Edge Functions

Run these in your own terminal (never paste the values into chat, issues
or commits):

```bash
supabase secrets set \
  REVENUECAT_WEBHOOK_SECRET=... \
  REVENUECAT_SECRET_API_KEY=... \
  R2_ACCOUNT_ID=... \
  R2_ACCESS_KEY_ID=... \
  R2_SECRET_ACCESS_KEY=... \
  R2_BUCKET=receipts
```

```bash
supabase functions deploy revenuecat-webhook --no-verify-jwt
```

```bash
supabase functions deploy refresh-entitlement receipt-url delete-account
```

**Test purchases.** Google Play license testers and RevenueCat's Test Store
buy for free, so by default the server ignores them: they never unlock
cloud sync. While you test the Pro flow end to end, set
`ALLOW_SANDBOX_PURCHASES=true` in the Edge Function secrets, and **delete it
before launch** (or use a separate Supabase project for testing).

`revenuecat-webhook` checks the Authorization header itself (RevenueCat
does not send a Supabase token). The other three require a signed-in user.

| Function | What it does |
|---|---|
| `revenuecat-webhook` | Logs each event once, then re-reads the purchaser's Pro from RevenueCat, so refunds, plan changes, transfers and late events always end in RevenueCat's current answer. |
| `refresh-entitlement` | Asks RevenueCat directly, right after a purchase, so sync works before the webhook arrives. |
| `receipt-url` | Gives a short-lived link for one photo in the user's own folder. Uploads need Pro, a synced transaction, and are signed for the exact size (max 10 MB, 2-minute link). |
| `delete-account` | Deletes the user's photos, synced records, entitlement and login. |
| `categorize` | Smart categories: sends merchant names (never amounts, dates or accounts) to Gemini and returns category ids from the app's own list. Off until the user allows it. Limited per hashed IP and per day for the whole app. |

**Gemini and the EU/UK.** Google's Gemini API terms allow only *paid*
services for apps offered to users in the EEA, Switzerland and the UK, and
the free tier lets Google use the content to improve its products. Create
the key in a Google Cloud project **with billing enabled** (Flash costs
little), then set `GEMINI_API_KEY`. `gemini-flash-latest` follows Google's
newest Flash model; set `GEMINI_MODEL` to a fixed model id to pin it.
Deploy with `supabase functions deploy categorize --no-verify-jwt` (free
users have no account; the daily limits protect the bill).

## 5. Sentry and PostHog

- **Sentry**: create a Flutter project and copy its DSN to `SENTRY_DSN`.
  The app sends no personal data, screenshots or view hierarchy.
- **PostHog**: copy the project API key to `POSTHOG_API_KEY` and set
  `POSTHOG_HOST` to `https://us.i.posthog.com` or `https://eu.i.posthog.com`.
  Events never contain amounts, names, notes or emails. There are no
  person profiles and no session replay. Nothing is sent until the user
  taps Accept on the first-launch question (PostHog starts opted out).

Funnels to build in PostHog: `app_opened → first_transaction_added`,
`paywall_viewed → purchase_started → purchase_completed`,
`sign_in_started → sign_in_completed → sync_completed`.

## 5b. Push notifications for Friends (Firebase Cloud Messaging)

Friend requests, shared bills, the wheel and challenges reach the other
person's phone as notifications. The database queues each message when
the action happens (`push_outbox`, migration `20261130000006_push.sql`);
the `push` Edge Function delivers them. Messages hold names and bill
titles, never amounts.

1. Create a Firebase project (console.firebase.google.com), add an
   Android app with package `com.devnestlab.tilly`. You do not need to
   download `google-services.json`.
2. From Project settings → General, copy into `env/dev.json` and
   `env/prod.json` (publishable values, safe in the app):
   `FIREBASE_API_KEY` (Web API key), `FIREBASE_APP_ID` (the Android app's
   App ID), `FIREBASE_SENDER_ID` (Project number), `FIREBASE_PROJECT_ID`.
3. Project settings → Service accounts → Generate new private key. Put the
   whole JSON file's content in the Supabase secret `FCM_SERVICE_ACCOUNT`
   (never in the app or the repo), e.g.
   `supabase secrets set FCM_SERVICE_ACCOUNT="$(cat key.json)"`, then
   delete the downloaded file.
4. `supabase functions deploy push` (it checks the caller's sign-in).

Without these, the app works as before and messages wait in the queue
for a day.

## 6. Check it end to end

With `env/prod.json` filled in, on a phone whose Google account is a
**license tester** in Play Console:

1. Profile → Get Pro → buy monthly. The test card charges nothing.
2. Profile → Cloud sync → Turn on → Create an account → the email arrives
   with a 6-digit code; enter it. Sign out and sign in again with the password.
3. Add an expense with a receipt photo, wait a few seconds, then check
   `sync_records` in the Supabase table editor and the photo in R2.
4. Sign in on a second phone with the same email: the data and photo
   appear.
5. Edit on both phones while one is offline, then reconnect: the newer
   edit wins on both.
6. Profile → Delete account: the rows and the R2 folder are gone, and the
   phone keeps its data.

## Tests that run without any of this

```bash
node --experimental-strip-types --test 'supabase/tests/*.test.ts'
```

```bash
bash supabase/tests/sql/run.sh
```

The first tests the webhook and function logic. The second runs the
migrations on a local PostgreSQL 16 and checks RLS, Pro-only writes,
newest-wins and the webhook's ordering. CI runs both on every push.
