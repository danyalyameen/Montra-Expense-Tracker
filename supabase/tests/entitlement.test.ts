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
      subscriptions: { pro_yearly: { store: "play_store", is_sandbox: false } },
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
          product_identifier: "pro_monthly",
        },
      },
      subscriptions: { pro_monthly: { is_sandbox: false } },
    },
  });
  assert.equal(s.proUntil, "2026-11-15T00:00:00.000Z");
});

test("lifetime has no end; no entitlement means no Pro", () => {
  assert.equal(
    proStatus({
      subscriber: {
        entitlements: {
          pro: { expires_date: null, product_identifier: "pro_lifetime" },
        },
        subscriptions: { pro_lifetime: { is_sandbox: false } },
      },
    }).proUntil,
    "9999-12-31T00:00:00.000Z",
  );
  assert.equal(proStatus({ subscriber: { entitlements: {} } }).proUntil, null);
  assert.equal(proStatus({}).proUntil, null);
});

test("a test purchase is not Pro unless testing is allowed", () => {
  const sandbox = {
    subscriber: {
      entitlements: {
        pro: {
          expires_date: "2099-01-01T00:00:00Z",
          product_identifier: "pro_monthly",
        },
      },
      subscriptions: { pro_monthly: { store: "test_store", is_sandbox: true } },
    },
  };
  assert.equal(proStatus(sandbox).proUntil, null);
  assert.equal(
    proStatus(sandbox, "pro", true).proUntil,
    "2099-01-01T00:00:00.000Z",
  );
  // Unknown provenance fails closed.
  assert.equal(
    proStatus({
      subscriber: {
        entitlements: { pro: { expires_date: "2099-01-01T00:00:00Z" } },
      },
    }).proUntil,
    null,
  );
});
