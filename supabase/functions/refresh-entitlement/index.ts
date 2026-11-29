// Asks RevenueCat directly whether the caller has Pro, and records it.
// The app calls this right after a purchase or restore, and when the
// server refused a sync, so Pro works before the webhook arrives.
import { syncEntitlementFromStore } from "../_shared/entitlement_sync.ts";
import { admin, caller, json } from "../_shared/supabase.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "method not allowed" });
  const user = await caller(req);
  if (!user) return json(401, { error: "sign in first" });

  // At most one store lookup per account every 15 seconds, so a client
  // cannot burn through the RevenueCat API quota by calling in a loop.
  const { data: recent } = await admin()
    .from("entitlements")
    .select("pro_until, updated_at")
    .eq("user_id", user.id)
    .maybeSingle();
  if (
    recent?.updated_at &&
    Date.now() - new Date(recent.updated_at).getTime() < 15_000
  ) {
    const pro = recent.pro_until != null &&
      new Date(recent.pro_until).getTime() > Date.now();
    return json(200, { pro, cached: true });
  }

  try {
    const status = await syncEntitlementFromStore(user.id);
    const pro = status.proUntil != null &&
      new Date(status.proUntil).getTime() > Date.now();
    return json(200, { pro });
  } catch {
    return json(502, { error: "store unavailable" });
  }
});
