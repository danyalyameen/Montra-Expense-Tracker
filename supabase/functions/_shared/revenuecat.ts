// RevenueCat webhook handling, kept free of Deno and Supabase APIs so it can
// be tested with Node (supabase/tests).

export interface RevenueCatEvent {
  id: string;
  type: string;
  app_user_id: string;
  original_app_user_id?: string;
  aliases?: string[];
  transferred_from?: string[];
  transferred_to?: string[];
  event_timestamp_ms: number;
  expiration_at_ms?: number | null;
  product_id?: string;
  store?: string;
  /** "PRODUCTION" or "SANDBOX" (test purchases). */
  environment?: string;
}

export interface EventUpdate {
  eventId: string;
  type: string;
  appUserId: string;
  userIds: string[];
  eventAt: string;
  expiresAt: string | null;
  productId: string | null;
  store: string | null;
}

/** Signed-in users are Supabase user ids; anonymous store ids are not. */
const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function toUpdate(e: RevenueCatEvent): EventUpdate {
  // The accounts whose Pro this event may change. Each is re-read from
  // RevenueCat, so the event's own fields are never trusted. Aliases are
  // left out: a purchase is never spread across merged identities.
  const ids =
    e.type === "TRANSFER"
      ? [...(e.transferred_from ?? []), ...(e.transferred_to ?? [])]
      : [e.app_user_id];
  const eventAt = new Date(e.event_timestamp_ms).toISOString();
  return {
    eventId: e.id,
    type: e.type === "TRANSFER" ? "EXPIRATION" : e.type,
    appUserId: e.app_user_id ?? "",
    userIds: [...new Set(ids.filter((id) => uuid.test(id)))],
    eventAt,
    expiresAt:
      e.expiration_at_ms == null
        ? null
        : new Date(e.expiration_at_ms).toISOString(),
    productId: e.product_id ?? null,
    store: e.store ?? null,
  };
}

/** Compares secrets without leaking how much of them matched. */
export function sameSecret(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  }
  return diff === 0;
}

export interface WebhookDeps {
  /** The Authorization value set in RevenueCat, e.g. "Bearer <secret>". */
  expectedAuthorization: string;
  /** Applies the update; false when the event was already seen. */
  apply: (update: EventUpdate, payload: unknown) => Promise<boolean>;
  /** Whether test purchases may change Pro (only while testing). */
  allowSandbox?: boolean;
}

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });

export async function handleWebhook(
  req: Request,
  deps: WebhookDeps,
): Promise<Response> {
  if (req.method !== "POST") return json(405, { error: "method not allowed" });
  if (
    !deps.expectedAuthorization ||
    !sameSecret(req.headers.get("authorization") ?? "", deps.expectedAuthorization)
  ) {
    return json(401, { error: "unauthorized" });
  }
  let payload: { event?: RevenueCatEvent };
  try {
    payload = await req.json();
  } catch {
    return json(400, { error: "invalid json" });
  }
  const e = payload.event;
  if (
    !e ||
    typeof e.id !== "string" ||
    typeof e.type !== "string" ||
    // TRANSFER events name the accounts in transferred_from/_to instead.
    (typeof e.app_user_id !== "string" && e.type !== "TRANSFER") ||
    typeof e.event_timestamp_ms !== "number"
  ) {
    return json(400, { error: "invalid event" });
  }
  // Test events from the dashboard only check the endpoint.
  if (e.type === "TEST") return json(200, { ok: true, test: true });
  // Test purchases are free: they never grant Pro on the live server.
  // Anything not marked PRODUCTION is treated as a test.
  if (e.environment !== "PRODUCTION" && !deps.allowSandbox) {
    return json(200, { ok: true, ignored: "sandbox" });
  }

  const applied = await deps.apply(toUpdate(e), payload);
  // 200 either way: RevenueCat retries anything else.
  return json(200, { ok: true, duplicate: !applied });
}
