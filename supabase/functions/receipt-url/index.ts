// Hands the app a short-lived link to upload or download one receipt
// photo in the user's own R2 folder. Uploading needs Pro.
import { presign } from "../_shared/r2.ts";
import { receiptKey } from "../_shared/receipt_key.ts";
import { admin, caller, json } from "../_shared/supabase.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "method not allowed" });
  const user = await caller(req);
  if (!user) return json(401, { error: "sign in first" });

  let body: { op?: string; transactionId?: unknown };
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "invalid json" });
  }
  const key = receiptKey(user.id, body.transactionId);
  if (!key || (body.op !== "put" && body.op !== "get")) {
    return json(400, { error: "invalid request" });
  }

  if (body.op === "put") {
    const { data } = await admin()
      .from("entitlements")
      .select("pro_until")
      .eq("user_id", user.id)
      .maybeSingle();
    if (!data?.pro_until || new Date(data.pro_until).getTime() <= Date.now()) {
      return json(403, { error: "pro required" });
    }
  }
  const url = await presign(body.op === "put" ? "PUT" : "GET", key);
  return json(200, { url });
});
