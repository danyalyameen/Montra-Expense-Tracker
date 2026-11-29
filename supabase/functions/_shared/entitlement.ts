// Reads Pro out of RevenueCat's REST API answer (GET /v1/subscribers/{id}).

export interface SubscriberEntitlement {
  expires_date?: string | null;
  grace_period_expires_date?: string | null;
  product_identifier?: string;
}

export interface SubscriberResponse {
  subscriber?: {
    entitlements?: Record<string, SubscriberEntitlement | undefined>;
    subscriptions?: Record<string, { store?: string } | undefined>;
  };
}

export interface ProStatus {
  /** ISO time Pro lasts until; far future for lifetime; null if never. */
  proUntil: string | null;
  productId: string | null;
  store: string | null;
}

const LIFETIME = "9999-12-31T00:00:00.000Z";

export function proStatus(
  body: SubscriberResponse,
  entitlement = "pro",
): ProStatus {
  const e = body.subscriber?.entitlements?.[entitlement];
  if (!e) return { proUntil: null, productId: null, store: null };
  // A billing problem keeps Pro through the store's grace period.
  const ends = [e.expires_date, e.grace_period_expires_date]
    .filter((d): d is string => typeof d === "string")
    .map((d) => new Date(d).getTime())
    .filter((t) => !Number.isNaN(t));
  const productId = e.product_identifier ?? null;
  return {
    proUntil:
      e.expires_date === null && ends.length === 0
        ? LIFETIME
        : ends.length === 0
          ? null
          : new Date(Math.max(...ends)).toISOString(),
    productId,
    store:
      productId == null
        ? null
        : body.subscriber?.subscriptions?.[productId]?.store ?? null,
  };
}
