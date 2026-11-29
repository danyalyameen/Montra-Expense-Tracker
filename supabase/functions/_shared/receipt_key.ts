// Where a receipt photo lives in R2: one folder per user, so a user can
// only ever be handed links inside their own folder.

const transactionId = /^[A-Za-z0-9_-]{1,100}$/;

export function receiptKey(userId: string, txId: unknown): string | null {
  if (typeof txId !== "string" || !transactionId.test(txId)) return null;
  return `${userId}/${txId}.jpg`;
}

/** Largest receipt photo accepted (the app shrinks photos well below it). */
export const MAX_RECEIPT_BYTES = 10 * 1024 * 1024;

/** The declared upload size if it is a whole number of bytes within limits. */
export function receiptSize(bytes: unknown): number | null {
  return typeof bytes === "number" && Number.isInteger(bytes) &&
      bytes > 0 && bytes <= MAX_RECEIPT_BYTES
    ? bytes
    : null;
}
