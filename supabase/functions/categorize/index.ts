// Chooses categories for merchant names with Gemini. The Gemini key lives
// only in this function's secrets (GEMINI_API_KEY). Free users have no
// account, so callers are limited per hashed IP per day (AI_DAILY_PER_IP)
// and the whole app per day (AI_DAILY_TOTAL).
import { handleCategorize } from "../_shared/categorize.ts";
import { admin } from "../_shared/supabase.ts";

const perIp = Number(Deno.env.get("AI_DAILY_PER_IP") ?? "30");
const total = Number(Deno.env.get("AI_DAILY_TOTAL") ?? "2000");

async function hash(s: string): Promise<string> {
  const d = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(`tilly-ai:${s}`),
  );
  return Array.from(new Uint8Array(d))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

async function take(bucket: string, limit: number): Promise<boolean> {
  const { data, error } = await admin().rpc("ai_take_quota", {
    p_bucket: bucket,
    p_limit: limit,
  });
  if (error) throw error;
  return data === true;
}

Deno.serve((req) => {
  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim();
  return handleCategorize(req, {
    apiKey: Deno.env.get("GEMINI_API_KEY") ?? "",
    model: Deno.env.get("GEMINI_MODEL") ?? "gemini-flash-latest",
    fetch,
    takeQuota: async () =>
      (await take(`ip:${await hash(ip || "unknown")}`, perIp)) &&
      (await take("global", total)),
  });
});
