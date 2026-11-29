// Asks RevenueCat directly whether the caller has Pro, and records it.
// The app calls this right after a purchase or restore, and when the
// server refused a sync, so Pro works before the webhook arrives.
import { proStatus } from "../_shared/entitlement.ts";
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

  const res = await fetch(
    `https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(user.id)}`,
    {
      headers: {
        authorization: `Bearer ${Deno.env.get("REVENUECAT_SECRET_API_KEY")}`,
      },
    },
  );
  if (!res.ok) return json(502, { error: "store unavailable" });
  const status = proStatus(
    await res.json(),
    "pro",
    Deno.env.get("ALLOW_SANDBOX_PURCHASES") === "true",
  );

  const { error } = await admin().from("entitlements").upsert({
    user_id: user.id,
    pro_until: status.proUntil,
    product_id: status.productId,
    store: status.store,
    // Newer than any earlier webhook event: this answer is current.
    last_event_at: new Date().toISOString(),
    updated_at: new Date().toISOString(),
  });
  if (error) return json(500, { error: "could not save" });

  const pro =
    status.proUntil != null && new Date(status.proUntil).getTime() > Date.now();
  return json(200, { pro });
});
