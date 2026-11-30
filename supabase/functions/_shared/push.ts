// Delivers queued friend notifications through Firebase Cloud Messaging
// (HTTP v1). Kept free of Deno and Supabase APIs so it can be tested with
// Node (supabase/tests).
//
// The caller can only deliver messages their own actions queued (the
// database decides who hears what), so this cannot be used to send
// anything else. The Firebase service account lives only in this
// function's secrets (FCM_SERVICE_ACCOUNT).

export interface OutboxRow {
  id: number;
  recipient: string;
  title: string;
  body: string;
  route: string;
}

export interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

export interface PushDeps {
  /** The signed-in caller's id, or null. */
  caller: (req: Request) => Promise<string | null>;
  /** Marks the caller's undelivered messages as sent and returns them. */
  claim: (actor: string, limit: number) => Promise<OutboxRow[]>;
  /** Device tokens per person. */
  tokens: (users: string[]) => Promise<Map<string, string[]>>;
  /** Forgets a token Firebase says is no longer valid. */
  dropToken: (token: string) => Promise<void>;
  account: ServiceAccount | null;
  fetch: typeof fetch;
  now?: () => number;
}

export const MAX_PER_CALL = 50;

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });

/** The FCM v1 message for one device. */
export function fcmMessage(row: OutboxRow, token: string) {
  return {
    message: {
      token,
      notification: { title: row.title, body: row.body },
      data: { route: row.route },
      android: {
        priority: "HIGH",
        notification: { channel_id: "friends", tag: row.route },
      },
    },
  };
}

const b64url = (bytes: Uint8Array) =>
  btoa(String.fromCharCode(...bytes))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");

const textB64url = (s: string) => b64url(new TextEncoder().encode(s));

function pemToDer(pem: string): Uint8Array {
  const body = pem
    .replace(/-----BEGIN [^-]+-----/, "")
    .replace(/-----END [^-]+-----/, "")
    .replace(/\s+/g, "");
  return Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
}

/** A signed JWT asking Google for a messaging access token. */
export async function signedAssertion(
  account: ServiceAccount,
  nowSeconds: number,
): Promise<string> {
  const header = textB64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = textB64url(
    JSON.stringify({
      iss: account.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: nowSeconds,
      exp: nowSeconds + 3600,
    }),
  );
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(`${header}.${claims}`),
    ),
  );
  return `${header}.${claims}.${b64url(signature)}`;
}

let cached: { token: string; until: number } | null = null;

/** For tests. */
export function resetTokenCache() {
  cached = null;
}

async function accessToken(deps: PushDeps): Promise<string> {
  const now = (deps.now ?? Date.now)();
  if (cached && cached.until > now + 60_000) return cached.token;
  const assertion = await signedAssertion(deps.account!, Math.floor(now / 1000));
  const res = await deps.fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw new Error(`google token ${res.status}`);
  const data = (await res.json()) as { access_token: string; expires_in: number };
  cached = { token: data.access_token, until: now + data.expires_in * 1000 };
  return data.access_token;
}

/** Firebase says this token will never work again. */
export async function isDeadToken(res: Response): Promise<boolean> {
  if (res.status === 404) return true;
  if (res.status !== 400) return false;
  try {
    const text = await res.text();
    return /UNREGISTERED|registration token is not a valid/i.test(text);
  } catch {
    return false;
  }
}

export async function handlePush(req: Request, deps: PushDeps): Promise<Response> {
  if (req.method !== "POST") return json(405, { error: "method not allowed" });
  const me = await deps.caller(req);
  if (!me) return json(401, { error: "sign in first" });
  // Without Firebase set up, messages stay queued (nothing is lost).
  if (!deps.account) return json(200, { sent: 0, configured: false });

  const rows = await deps.claim(me, MAX_PER_CALL);
  if (rows.length === 0) return json(200, { sent: 0 });
  const byUser = await deps.tokens([...new Set(rows.map((r) => r.recipient))]);
  const auth = await accessToken(deps);
  const url =
    `https://fcm.googleapis.com/v1/projects/${deps.account.project_id}/messages:send`;

  let sent = 0;
  for (const row of rows) {
    for (const token of byUser.get(row.recipient) ?? []) {
      const res = await deps.fetch(url, {
        method: "POST",
        headers: {
          authorization: `Bearer ${auth}`,
          "content-type": "application/json",
        },
        body: JSON.stringify(fcmMessage(row, token)),
      });
      if (res.ok) {
        sent++;
      } else if (await isDeadToken(res)) {
        await deps.dropToken(token);
      }
    }
  }
  return json(200, { sent });
}
