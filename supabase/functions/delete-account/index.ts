// Deletes the caller's account. Their synced records and entitlement go
// with it (foreign keys cascade); receipt photos in R2 are removed too.
// Store subscriptions are cancelled by the user in Google Play / the App
// Store; the app says so before deleting.
import { deleteReceipts } from "../_shared/r2.ts";
import { admin, caller, json } from "../_shared/supabase.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "method not allowed" });
  const user = await caller(req);
  if (!user) return json(401, { error: "sign in first" });

  await deleteReceipts(user.id);
  const { error } = await admin().auth.admin.deleteUser(user.id);
  if (error) return json(500, { error: "could not delete" });
  return json(200, { deleted: true });
});
