// Cloudflare R2 through its S3 API, signed with the R2 keys that live only
// in this function's secrets. The app never sees them: it gets short-lived
// presigned links for one photo at a time.
import { AwsClient } from "npm:aws4fetch@1";
import { deleteReceiptsWith } from "./r2_delete.ts";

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

/**
 * A link valid for [seconds] to upload (PUT) or download (GET) [key]. For
 * uploads, [headers] (content-length, content-type) are signed too, so R2
 * refuses a body of any other size or type.
 */
export async function presign(
  method: "GET" | "PUT",
  key: string,
  seconds = 300,
  headers: Record<string, string> = {},
): Promise<string> {
  const url = new URL(`${bucketUrl()}/${key}`);
  url.searchParams.set("X-Amz-Expires", String(seconds));
  const signed = await client().sign(new Request(url, { method, headers }), {
    aws: { signQuery: true, allHeaders: true },
  });
  return signed.url;
}

/** Removes every photo under the user's folder (account deletion). */
export async function deleteReceipts(userId: string): Promise<void> {
  // Without R2 configured no photo can ever have been uploaded.
  if (!configured()) return;
  const s3 = client();
  await deleteReceiptsWith((input, init) => s3.fetch(input, init), bucketUrl(), userId);
}
