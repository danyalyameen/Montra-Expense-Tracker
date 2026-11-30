// Sends the friend notifications the caller's own actions queued (a new
// bill, a spin, a friend request...) to the people concerned, through
// Firebase Cloud Messaging. The app calls this right after such an action
// and when it opens. The Firebase service account JSON lives only in this
// function's secrets (FCM_SERVICE_ACCOUNT); without it, nothing is sent
// and messages wait in the queue for a day.
import { handlePush, type ServiceAccount } from "../_shared/push.ts";
import { admin, caller } from "../_shared/supabase.ts";

function account(): ServiceAccount | null {
  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!raw) return null;
  try {
    const a = JSON.parse(raw) as ServiceAccount;
    return a.project_id && a.client_email && a.private_key ? a : null;
  } catch {
    return null;
  }
}

Deno.serve((req) =>
  handlePush(req, {
    caller: async (r) => (await caller(r))?.id ?? null,
    claim: async (actor, limit) => {
      const { data, error } = await admin().rpc("claim_push", {
        p_actor: actor,
        p_limit: limit,
      });
      if (error) throw error;
      return data ?? [];
    },
    tokens: async (users) => {
      const { data, error } = await admin()
        .from("push_tokens")
        .select("token, user_id")
        .in("user_id", users);
      if (error) throw error;
      const map = new Map<string, string[]>();
      for (const row of data ?? []) {
        map.set(row.user_id, [...(map.get(row.user_id) ?? []), row.token]);
      }
      return map;
    },
    dropToken: async (token) => {
      await admin().from("push_tokens").delete().eq("token", token);
    },
    account: account(),
    fetch,
  })
);
