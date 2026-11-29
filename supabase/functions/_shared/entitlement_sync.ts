// Writes a user's Pro from RevenueCat's current answer, the single source
// of truth for both the webhook and refresh-entitlement.
import { proStatus, type ProStatus } from "./entitlement.ts";
import { admin } from "./supabase.ts";

export const allowSandbox = () =>
  Deno.env.get("ALLOW_SANDBOX_PURCHASES") === "true";

/** Asks RevenueCat for [userId]'s Pro and stores it. Throws if either fails. */
export async function syncEntitlementFromStore(userId: string): Promise<ProStatus> {
  const res = await fetch(
    `https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(userId)}`,
    {
      headers: {
        authorization: `Bearer ${Deno.env.get("REVENUECAT_SECRET_API_KEY")}`,
      },
    },
  );
  if (!res.ok) throw new Error(`RevenueCat ${res.status}`);
  const status = proStatus(await res.json(), "pro", allowSandbox());
  const now = new Date().toISOString();
  const { error } = await admin().from("entitlements").upsert({
    user_id: userId,
    pro_until: status.proUntil,
    product_id: status.productId,
    store: status.store,
    last_event_at: now,
    updated_at: now,
  });
  // 23503: not a Tilly account (yet); nothing to store.
  if (error && error.code !== "23503") throw error;
  return status;
}
