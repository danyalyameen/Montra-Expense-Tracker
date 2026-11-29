# Needs validation

1. **R2 enforces signed content-length** (`supabase/functions/_shared/r2.ts:32`). Blocker: needs a live bucket. Owner check: with a test account, get an upload URL for a 1 KB receipt and PUT 2 KB; expect 403.
2. **RevenueCat restore behaviour** (`supabase/functions/_shared/revenuecat.ts`). Blocker: dashboard setting. Owner check: Project settings → Restore behavior = "Transfer to new App User ID".
3. **ALLOW_SANDBOX_PURCHASES on the live project** (`supabase/functions/_shared/entitlement_sync.ts:6`). Blocker: secret values unreadable. Owner check: the secret is absent before launch.
4. **No per-user record count cap** (`supabase/migrations/20261129000004_sync_record_size.sql`). Blocker: owner decision on quotas. Local step: insert 100k rows for one user in the SQL harness and measure.
