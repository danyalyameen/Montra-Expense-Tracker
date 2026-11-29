// Run: node --experimental-strip-types --test supabase/tests/
import assert from "node:assert/strict";
import { test } from "node:test";
import {
  handleWebhook,
  sameSecret,
  toUpdate,
  type EventUpdate,
} from "../functions/_shared/revenuecat.ts";

const user = "6f1c2a8e-3b4d-4c5e-9f60-718293a4b5c6";

const event = (over: Record<string, unknown> = {}) => ({
  api_version: "1.0",
  event: {
    id: "evt-1",
    type: "INITIAL_PURCHASE",
    app_user_id: user,
    aliases: ["$RCAnonymousID:abc", user],
    event_timestamp_ms: 1_796_000_000_000,
    expiration_at_ms: 1_798_600_000_000,
    product_id: "pro_yearly",
    store: "PLAY_STORE",
    environment: "PRODUCTION",
    ...over,
  },
});

const request = (body: unknown, auth = "Bearer s3cret", method = "POST") =>
  new Request("https://x/revenuecat-webhook", {
    method,
    headers: { authorization: auth, "content-type": "application/json" },
    body: method === "POST" ? JSON.stringify(body) : undefined,
  });

function deps(seen = new Set<string>()) {
  const applied: EventUpdate[] = [];
  return {
    applied,
    deps: {
      expectedAuthorization: "Bearer s3cret",
      apply: async (u: EventUpdate) => {
        if (seen.has(u.eventId)) return false;
        seen.add(u.eventId);
        applied.push(u);
        return true;
      },
    },
  };
}

test("only signed-in users, once each", () => {
  const u = toUpdate(event().event);
  assert.deepEqual(u.userIds, [user]);
  assert.equal(u.expiresAt, new Date(1_798_600_000_000).toISOString());
});

test("a transfer re-checks both the accounts it leaves and joins", () => {
  const other = "11111111-2222-4333-8444-555555555555";
  const u = toUpdate(
    event({ type: "TRANSFER", transferred_from: [other], transferred_to: [user] })
      .event,
  );
  assert.equal(u.type, "EXPIRATION");
  assert.deepEqual(u.userIds, [other, user]);
});

test("rejects wrong secrets and methods", async () => {
  const { deps: d, applied } = deps();
  assert.equal((await handleWebhook(request(event(), "Bearer nope"), d)).status, 401);
  assert.equal((await handleWebhook(request(event(), ""), d)).status, 401);
  assert.equal((await handleWebhook(request(null, "Bearer s3cret", "GET"), d)).status, 405);
  assert.equal(applied.length, 0);
  // No configured secret means nobody gets in.
  const open = { ...d, expectedAuthorization: "" };
  assert.equal((await handleWebhook(request(event(), ""), open)).status, 401);
});

test("rejects malformed events", async () => {
  const { deps: d } = deps();
  assert.equal((await handleWebhook(request({ event: { id: 1 } }), d)).status, 400);
  const bad = new Request("https://x", {
    method: "POST",
    headers: { authorization: "Bearer s3cret" },
    body: "{not json",
  });
  assert.equal((await handleWebhook(bad, d)).status, 400);
});

test("a retried event is applied once and still answered 200", async () => {
  const { deps: d, applied } = deps();
  const first = await handleWebhook(request(event()), d);
  const again = await handleWebhook(request(event()), d);
  assert.equal(first.status, 200);
  assert.equal(again.status, 200);
  assert.deepEqual(await again.json(), { ok: true, duplicate: true });
  assert.equal(applied.length, 1);
});

test("secrets compare exactly", () => {
  assert.ok(sameSecret("abc", "abc"));
  assert.ok(!sameSecret("abc", "abd"));
  assert.ok(!sameSecret("abc", "abcd"));
});

test("test purchases never grant Pro unless testing is allowed", async () => {
  for (const environment of ["SANDBOX", undefined]) {
    const { applied, deps: d } = deps();
    const res = await handleWebhook(request(event({ environment })), d);
    assert.equal(res.status, 200, "answered so RevenueCat stops retrying");
    assert.deepEqual(await res.json(), { ok: true, ignored: "sandbox" });
    assert.equal(applied.length, 0);
  }
  const { applied, deps: d } = deps();
  await handleWebhook(request(event({ environment: "SANDBOX" })), {
    ...d,
    allowSandbox: true,
  });
  assert.equal(applied.length, 1);
});

test("aliases never receive another account's purchase", () => {
  const other = "11111111-2222-4333-8444-555555555555";
  const u = toUpdate(event({ aliases: [user, other] }).event);
  assert.deepEqual(u.userIds, [user]);
});

test("a transfer without app_user_id is still processed", async () => {
  const other = "11111111-2222-4333-8444-555555555555";
  const { applied, deps: d } = deps();
  const res = await handleWebhook(
    request(event({
      type: "TRANSFER",
      app_user_id: undefined,
      transferred_from: [other],
      transferred_to: [user],
    })),
    d,
  );
  assert.equal(res.status, 200);
  assert.deepEqual(applied[0].userIds, [other, user]);
});
