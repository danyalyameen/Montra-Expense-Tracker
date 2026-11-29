// RevenueCat → Supabase: keeps public.entitlements in step with purchases,
// renewals, cancellations and expiries. Configure in RevenueCat
// (Integrations → Webhooks) with this function's URL and the Authorization
// header "Bearer <REVENUECAT_WEBHOOK_SECRET>".
import { createClient } from "npm:@supabase/supabase-js@2";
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
    allowSandbox: Deno.env.get("ALLOW_SANDBOX_PURCHASES") === "true",
    apply: async (u, payload) => {
      const { data, error } = await db.rpc("apply_revenuecat_event", {
        p_event_id: u.eventId,
        p_type: u.type,
        p_app_user_id: u.appUserId,
        p_user_ids: u.userIds,
        p_event_at: u.eventAt,
        p_expires_at: u.expiresAt,
        p_product_id: u.productId,
        p_store: u.store,
        p_payload: payload,
      });
      if (error) throw error;
      return data as boolean;
    },
  })
);
