import assert from "node:assert/strict";
import { test } from "node:test";
import { receiptSize, MAX_RECEIPT_BYTES } from "../functions/_shared/receipt_key.ts";
import { deleteReceiptsWith } from "../functions/_shared/r2_delete.ts";

test("only whole, positive sizes up to the cap are accepted", () => {
  assert.equal(receiptSize(1000), 1000);
  assert.equal(receiptSize(MAX_RECEIPT_BYTES), MAX_RECEIPT_BYTES);
  for (const bad of [0, -1, 1.5, MAX_RECEIPT_BYTES + 1, "1000", null, undefined]) {
    assert.equal(receiptSize(bad), null, String(bad));
  }
});

const bucket = "https://acct.r2.cloudflarestorage.com/receipts";
function fakeR2(pages: string[][], { listStatus = 200, deleteStatus = 204 } = {}) {
  const deleted: string[] = [];
  let page = 0;
  const fetch = async (input: string | URL, init?: RequestInit) => {
    if (init?.method === "DELETE") {
      deleted.push(String(input).slice(bucket.length + 1));
      return new Response(null, { status: deleteStatus });
    }
    const keys = pages[page] ?? [];
    const more = page < pages.length - 1;
    page++;
    const xml = keys.map((k) => `<Key>${k}</Key>`).join("") +
      (more ? `<NextContinuationToken>t${page}</NextContinuationToken>` : "");
    return new Response(xml, { status: listStatus });
  };
  return { fetch, deleted };
}

test("deletes every page of the user's folder", async () => {
  const r2 = fakeR2([["u/a.jpg", "u/b.jpg"], ["u/c.jpg"]]);
  await deleteReceiptsWith(r2.fetch, bucket, "u");
  assert.deepEqual(r2.deleted, ["u/a.jpg", "u/b.jpg", "u/c.jpg"]);
});

test("a failed listing is an error, not an empty folder", async () => {
  const r2 = fakeR2([["u/a.jpg"]], { listStatus: 500 });
  await assert.rejects(deleteReceiptsWith(r2.fetch, bucket, "u"));
  assert.deepEqual(r2.deleted, []);
});

test("a failed delete is an error; an already-missing photo is fine", async () => {
  await assert.rejects(
    deleteReceiptsWith(fakeR2([["u/a.jpg"]], { deleteStatus: 500 }).fetch, bucket, "u"),
  );
  await deleteReceiptsWith(fakeR2([["u/a.jpg"]], { deleteStatus: 404 }).fetch, bucket, "u");
});
