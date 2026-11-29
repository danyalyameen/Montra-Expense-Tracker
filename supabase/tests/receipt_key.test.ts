import assert from "node:assert/strict";
import { test } from "node:test";
import { receiptKey } from "../functions/_shared/receipt_key.ts";

const user = "6f1c2a8e-3b4d-4c5e-9f60-718293a4b5c6";

test("each user gets their own folder", () => {
  assert.equal(
    receiptKey(user, "1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed"),
    `${user}/1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed.jpg`,
  );
});

test("ids that could escape the folder are refused", () => {
  for (const bad of ["../other/x", "a/b", "", "x".repeat(101), 42, null, "a b"]) {
    assert.equal(receiptKey(user, bad), null, String(bad));
  }
});
