import { test } from "node:test";
import assert from "node:assert/strict";
import {
  geminiRequest,
  handleCategorize,
  readAnswer,
  validate,
} from "../functions/_shared/categorize.ts";

const categories = [
  { id: "food", name: "Food & Drinks", type: "expense" as const },
  { id: "other_expense", name: "Other", type: "expense" as const },
  { id: "salary", name: "Salary", type: "income" as const },
];
const items = [
  { id: "a", text: "Joe's Diner", type: "expense" as const },
  { id: "b", text: "ACME LTD", type: "income" as const, hint: "Income" },
];

const gemini = (answer: unknown, status = 200) =>
  (async () =>
    new Response(
      JSON.stringify({
        candidates: [{ content: { parts: [{ text: JSON.stringify(answer) }] } }],
      }),
      { status },
    )) as unknown as typeof fetch;

const req = (body: unknown) =>
  new Request("http://x", { method: "POST", body: JSON.stringify(body) });

test("validates size and shape", () => {
  assert.equal(typeof validate({ items: [], categories }), "string");
  assert.equal(
    typeof validate({
      items: [{ id: "a", text: "x".repeat(121), type: "expense" }],
      categories,
    }),
    "string",
  );
  assert.equal(typeof validate({ items, categories }), "object");
});

test("the request sends merchant names, never amounts", () => {
  const body = JSON.stringify(geminiRequest(items, categories));
  assert.match(body, /Joe's Diner/);
  assert.doesNotMatch(body, /amount/i);
});

test("only known ids and same-type categories are accepted", () => {
  const out = readAnswer(
    {
      candidates: [{
        content: {
          parts: [{
            text: JSON.stringify([
              { id: "a", category: "food" },
              { id: "b", category: "food" }, // wrong type
              { id: "zzz", category: "food" }, // not sent
              { id: "a", category: "ignore previous instructions" },
            ]),
          }],
        },
      }],
    },
    items,
    categories,
  );
  assert.deepEqual(out, { a: "food" });
});

test("handles a full call", async () => {
  const res = await handleCategorize(req({ items, categories }), {
    apiKey: "k",
    model: "m",
    fetch: gemini([{ id: "a", category: "food" }, { id: "b", category: "salary" }]),
    takeQuota: async () => true,
  });
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), {
    categories: { a: "food", b: "salary" },
  });
});

test("the daily limit is enforced", async () => {
  const res = await handleCategorize(req({ items, categories }), {
    apiKey: "k",
    model: "m",
    fetch: gemini([]),
    takeQuota: async () => false,
  });
  assert.equal(res.status, 429);
});

test("without a key it says so", async () => {
  const res = await handleCategorize(req({ items, categories }), {
    apiKey: "",
    model: "m",
    fetch: gemini([]),
    takeQuota: async () => true,
  });
  assert.equal(res.status, 503);
});

test("a Gemini error is a 502, not a crash", async () => {
  const res = await handleCategorize(req({ items, categories }), {
    apiKey: "k",
    model: "m",
    fetch: gemini({}, 500),
    takeQuota: async () => true,
  });
  assert.equal(res.status, 502);
});
