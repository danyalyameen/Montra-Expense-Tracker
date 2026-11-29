// Deleting a user's receipt folder, kept free of Deno and npm imports so it
// can be tested with Node (supabase/tests).

export type Fetch = (input: string | URL, init?: RequestInit) => Promise<Response>;

/**
 * Removes every photo under [userId]'s folder. Throws if R2 refuses a
 * listing or a delete, so account deletion never reports success while
 * photos remain.
 */
export async function deleteReceiptsWith(
  s3fetch: Fetch,
  bucket: string,
  userId: string,
): Promise<void> {
  let token: string | null = null;
  do {
    const list = new URL(bucket);
    list.searchParams.set("list-type", "2");
    list.searchParams.set("prefix", `${userId}/`);
    if (token) list.searchParams.set("continuation-token", token);
    const res = await s3fetch(list);
    if (!res.ok) throw new Error(`R2 list failed: ${res.status}`);
    const xml = await res.text();
    const keys = [...xml.matchAll(/<Key>([^<]+)<\/Key>/g)].map((m) => m[1]);
    for (const key of keys) {
      const del = await s3fetch(`${bucket}/${key}`, { method: "DELETE" });
      if (!del.ok && del.status !== 404) {
        throw new Error(`R2 delete failed: ${del.status}`);
      }
    }
    token = xml.match(/<NextContinuationToken>([^<]+)</)?.[1] ?? null;
  } while (token);
}
