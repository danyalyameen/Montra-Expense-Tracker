// Where a receipt photo lives in R2: one folder per user, so a user can
// only ever be handed links inside their own folder.

const transactionId = /^[A-Za-z0-9_-]{1,100}$/;

export function receiptKey(userId: string, txId: unknown): string | null {
  if (typeof txId !== "string" || !transactionId.test(txId)) return null;
  return `${userId}/${txId}.jpg`;
}
