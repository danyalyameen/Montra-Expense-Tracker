import { test } from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync, createVerify } from "node:crypto";
import {
  fcmMessage,
  handlePush,
  MAX_PER_CALL,
  type OutboxRow,
  type PushDeps,
  resetTokenCache,
  signedAssertion,
} from "../functions/_shared/push.ts";

const { privateKey, publicKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
});
const account = {
  project_id: "tilly-test",
  client_email: "push@tilly-test.iam.gserviceaccount.com",
  private_key: privateKey.export({ type: "pkcs8", format: "pem" }).toString(),
};

const row = (id: number, recipient: string): OutboxRow => ({
  id,
  recipient,
  title: "Ann added you to the wheel",
  body: "“Dinner”: are you in?",
  route: "/friends/bill/x",
});

const post = () => new Request("http://x", { method: "POST" });

function deps(over: Partial<PushDeps> = {}) {
  const calls: { url: string; body: string }[] = [];
  const dropped: string[] = [];
  const claimed: string[] = [];
  const d: PushDeps = {
    caller: async () => "ann",
    claim: async (actor) => {
      claimed.push(actor);
      return [row(1, "bob"), row(2, "cat")];
    },
    tokens: async () =>
      new Map([
        ["bob", ["bob-phone", "bob-old-phone"]],
        ["cat", ["cat-phone"]],
      ]),
    dropToken: async (t) => {
      dropped.push(t);
    },
    account,
    fetch: (async (url: string, init: RequestInit) => {
      calls.push({ url, body: String(init.body) });
      if (url.includes("oauth2")) {
        return new Response(
          JSON.stringify({ access_token: "ya29.test", expires_in: 3600 }),
        );
      }
      if (String(init.body).includes("bob-old-phone")) {
        return new Response('{"error":{"status":"NOT_FOUND"}}', { status: 404 });
      }
      return new Response("{}");
    }) as unknown as typeof fetch,
    now: () => 1_700_000_000_000,
    ...over,
  };
  return { d, calls, dropped, claimed };
}

test("the message has the route and no amount fields", () => {
  const m = fcmMessage(row(1, "bob"), "tok").message;
  assert.equal(m.token, "tok");
  assert.equal(m.data.route, "/friends/bill/x");
  assert.equal(m.android.notification.channel_id, "friends");
});

test("the Google assertion is a valid RS256 JWT for messaging", async () => {
  const jwt = await signedAssertion(account, 1000);
  const [h, c, s] = jwt.split(".");
  const claims = JSON.parse(Buffer.from(c, "base64url").toString());
  assert.equal(claims.iss, account.client_email);
  assert.equal(claims.scope, "https://www.googleapis.com/auth/firebase.messaging");
  assert.equal(claims.exp - claims.iat, 3600);
  const ok = createVerify("RSA-SHA256")
    .update(`${h}.${c}`)
    .verify(publicKey, Buffer.from(s, "base64url"));
  assert.ok(ok);
});

test("sends the caller's messages to every device, drops dead tokens", async () => {
  resetTokenCache();
  const { d, calls, dropped, claimed } = deps();
  const res = await handlePush(post(), d);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { sent: 2 });
  assert.deepEqual(claimed, ["ann"]);
  const sends = calls.filter((c) => c.url.includes("fcm.googleapis.com"));
  assert.equal(sends.length, 3);
  assert.ok(sends[0].url.includes("/projects/tilly-test/messages:send"));
  assert.deepEqual(dropped, ["bob-old-phone"]);
});

test("refuses strangers and other methods", async () => {
  const { d } = deps({ caller: async () => null });
  assert.equal((await handlePush(post(), d)).status, 401);
  assert.equal(
    (await handlePush(new Request("http://x"), deps().d)).status,
    405,
  );
});

test("without Firebase set up, nothing is claimed (messages wait)", async () => {
  const { d, claimed } = deps({ account: null });
  const res = await handlePush(post(), d);
  assert.deepEqual(await res.json(), { sent: 0, configured: false });
  assert.deepEqual(claimed, []);
});

test("asks for at most a fixed batch", async () => {
  resetTokenCache();
  let asked = 0;
  const { d } = deps({
    claim: async (_a, limit) => {
      asked = limit;
      return [];
    },
  });
  await handlePush(post(), d);
  assert.equal(asked, MAX_PER_CALL);
});
