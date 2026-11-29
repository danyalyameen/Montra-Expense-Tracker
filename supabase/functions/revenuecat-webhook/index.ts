// RevenueCat → Supabase. Each event is logged once, then the Pro of every
// account it concerns is re-read from RevenueCat's REST API (never taken
// from the event itself), so refunds, product changes, transfers and
// out-of-order delivery always end in RevenueCat's current answer.
// Configure in RevenueCat (Integrations → Webhooks) with this function's
// URL and the Authorization header "Bearer <REVENUECAT_WEBHOOK_SECRET>".
import { createClient } from "npm:@supabase/supabase-js@2";
import { allowSandbox, syncEntitlementFromStore } from "../_shared/entitlement_sync.ts";
import { handleWebhook } from "../_shared/revenuecat.ts";

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);
const secret = Deno.env.get("REVENUECAT_WEBHOOK_SECRET") ?? "";

Deno.serve((req) =>
  handleWebhook(req, {
    expectedAuthorization: secret ? `Bearer ${secret}` : "",
    allowSandbox: allowSandbox(),
    apply: async (u, payload) => {
      // Log the event once (no entitlement change here); a retry stops.
      const { data: fresh, error } = await db.rpc("apply_revenuecat_event", {
        p_event_id: u.eventId,
        p_type: u.type,
        p_app_user_id: u.appUserId,
        p_user_ids: [],
        p_event_at: u.eventAt,
        p_expires_at: u.expiresAt,
        p_product_id: u.productId,
        p_store: u.store,
        p_payload: payload,
      });
      if (error) throw error;
      // A failure throws, so RevenueCat retries; re-reading is idempotent.
      for (const id of u.userIds) await syncEntitlementFromStore(id);
      return fresh as boolean;
    },
  })
);
