import assert from "node:assert/strict";
import { test } from "node:test";
import { proStatus } from "../functions/_shared/entitlement.ts";

test("a subscription runs until it expires", () => {
  const s = proStatus({
    subscriber: {
      entitlements: {
        pro: {
          expires_date: "2027-11-29T10:00:00Z",
          product_identifier: "pro_yearly",
        },
      },
      subscriptions: { pro_yearly: { store: "play_store" } },
    },
  });
  assert.equal(s.proUntil, "2027-11-29T10:00:00.000Z");
  assert.equal(s.productId, "pro_yearly");
  assert.equal(s.store, "play_store");
});

test("a billing problem keeps Pro through the grace period", () => {
  const s = proStatus({
    subscriber: {
      entitlements: {
        pro: {
          expires_date: "2026-11-01T00:00:00Z",
          grace_period_expires_date: "2026-11-15T00:00:00Z",
        },
      },
    },
  });
  assert.equal(s.proUntil, "2026-11-15T00:00:00.000Z");
});

test("lifetime has no end; no entitlement means no Pro", () => {
  assert.equal(
    proStatus({ subscriber: { entitlements: { pro: { expires_date: null } } } })
      .proUntil,
    "9999-12-31T00:00:00.000Z",
  );
  assert.equal(proStatus({ subscriber: { entitlements: {} } }).proUntil, null);
  assert.equal(proStatus({}).proUntil, null);
});
