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

  try {
    await deleteReceipts(user.id);
  } catch {
    // Keep the account so the user can retry; never report a partial erase.
    return json(500, { error: "could not delete photos, try again" });
  }
  const { error } = await admin().auth.admin.deleteUser(user.id);
  if (error) return json(500, { error: "could not delete" });
  // A link handed out just before may still upload once; sweep again.
  await deleteReceipts(user.id).catch(() => {});
  return json(200, { deleted: true });
});
