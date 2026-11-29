# Tilly security audit (run-1)

**Profile:** quick (partial pass). **Scope:** lib, supabase, android, ios, integration_test, .github, env, tool. **Source ref:** a8a200f, fixes through 4636d92. **Execution:** sandboxed, source and local tests only; no traffic sent to live services. 4 hunters (mobile/IPC, data isolation, auth/payments, supply chain), 1 independent verifier (quick profile merges Phase 3 and 5).

## Posture

The money path was the main risk: before this audit, free test purchases and RevenueCat aliases could unlock Pro, and a shared phone could leak one account's data or purchase into another. All six confirmed issues are fixed, covered by tests, and the fixed webhook is deployed. Four leads need a dashboard check by the owner.

## Confirmed (all fixed)

| Severity | Title | Boundary | Result after fix |
|---|---|---|---|
| High | Free test purchases unlock server-side Pro | RevenueCat → webhook / refresh | Sandbox ignored unless ALLOW_SANDBOX_PURCHASES=true |
| Medium | Webhook spread Pro across aliases | Webhook → entitlements | Only purchaser re-read from RevenueCat REST |
| Medium | Purchase credited to previous account | App → RevenueCat | logIn(current user) before buy/restore |
| Medium | Another account's local data uploaded | Phone → cloud sync | Start fresh / Add data choice required |
| Low | Unbounded receipt uploads | receipt-url → R2 | 10 MB, signed length/type, existing transaction |
| Low | Deletion ignored R2 failures | delete-account | 500 and account kept until photos are gone |

Details: `findings.json`.

## Needs validation (owner checks)

See `NEEDS-VALIDATION.md`: R2 enforcement of signed length, RevenueCat restore behaviour, ALLOW_SANDBOX_PURCHASES on the live project, unbounded record count.

## Hardening and positive patterns

- Positive: RLS on every table, Pro writes gated by `caller_is_pro()`, definer functions revoked from anon/authenticated, only publishable keys in the app, constant-time webhook secret check, 64 KB record cap, 15 s refresh throttle.
- Hardening: consider `android:allowBackup="false"` or backup rules excluding the database; consider an in-app way to change the analytics answer (GDPR withdrawal).

## Coverage

All in-scope folders reviewed by at least one hunter; 10 candidates, each independently decided (6 confirmed, 4 needs validation, 0 rejected). Out of scope: live Supabase/R2/RevenueCat behaviour, third-party SDK internals.
