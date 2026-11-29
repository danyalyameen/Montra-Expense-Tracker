// Cloudflare R2 through its S3 API, signed with the R2 keys that live only
// in this function's secrets. The app never sees them: it gets short-lived
// presigned links for one photo at a time.
import { AwsClient } from "npm:aws4fetch@1";

const env = (name: string) => Deno.env.get(name) ?? "";

const configured = () =>
  env("R2_ACCOUNT_ID") && env("R2_ACCESS_KEY_ID") &&
  env("R2_SECRET_ACCESS_KEY") && env("R2_BUCKET");

const client = () =>
  new AwsClient({
    accessKeyId: env("R2_ACCESS_KEY_ID"),
    secretAccessKey: env("R2_SECRET_ACCESS_KEY"),
    service: "s3",
    region: "auto",
  });

const bucketUrl = () =>
  `https://${env("R2_ACCOUNT_ID")}.r2.cloudflarestorage.com/${env("R2_BUCKET")}`;

/** A link valid for [seconds] to upload (PUT) or download (GET) [key]. */
export async function presign(
  method: "GET" | "PUT",
  key: string,
  seconds = 300,
): Promise<string> {
  const url = new URL(`${bucketUrl()}/${key}`);
  url.searchParams.set("X-Amz-Expires", String(seconds));
  const signed = await client().sign(new Request(url, { method }), {
    aws: { signQuery: true },
  });
  return signed.url;
}

/** Removes every photo under the user's folder (account deletion). */
export async function deleteReceipts(userId: string): Promise<void> {
  if (!configured()) return;
  const s3 = client();
  let token: string | null = null;
  do {
    const list = new URL(bucketUrl());
    list.searchParams.set("list-type", "2");
    list.searchParams.set("prefix", `${userId}/`);
    if (token) list.searchParams.set("continuation-token", token);
    const xml = await (await s3.fetch(list)).text();
    const keys = [...xml.matchAll(/<Key>([^<]+)<\/Key>/g)].map((m) => m[1]);
    for (const key of keys) {
      await s3.fetch(`${bucketUrl()}/${key}`, { method: "DELETE" });
    }
    token = xml.match(/<NextContinuationToken>([^<]+)</)?.[1] ?? null;
  } while (token);
}
