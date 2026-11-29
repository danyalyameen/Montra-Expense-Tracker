// Hands the app a short-lived link to upload or download one receipt
// photo in the user's own R2 folder. Uploading needs Pro.
import { presign } from "../_shared/r2.ts";
import { receiptKey, receiptSize } from "../_shared/receipt_key.ts";
import { admin, caller, json } from "../_shared/supabase.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "method not allowed" });
  const user = await caller(req);
  if (!user) return json(401, { error: "sign in first" });

  let body: { op?: string; transactionId?: unknown; bytes?: unknown };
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
    const bytes = receiptSize(body.bytes);
    if (bytes == null) return json(400, { error: "photo too large" });
    const db = admin();
    const { data } = await db
      .from("entitlements")
      .select("pro_until")
      .eq("user_id", user.id)
      .maybeSingle();
    if (!data?.pro_until || new Date(data.pro_until).getTime() <= Date.now()) {
      return json(403, { error: "pro required" });
    }
    // Only for a transaction this account has synced, so the bucket holds
    // at most one photo per real transaction.
    const { data: tx } = await db
      .from("sync_records")
      .select("id")
      .eq("user_id", user.id)
      .eq("kind", "transaction")
      .eq("id", body.transactionId as string)
      .eq("deleted", false)
      .maybeSingle();
    if (!tx) return json(404, { error: "unknown transaction" });
    const url = await presign("PUT", key, 120, {
      "content-length": String(bytes),
      "content-type": "image/jpeg",
    });
    return json(200, { url });
  }
  const url = await presign("GET", key);
  return json(200, { url });
});
