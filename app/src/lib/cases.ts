/** Case statuses, in lifecycle order. */
export const STATUSES = ["SUBMITTED", "PENDING_REVIEW", "APPROVED", "DENIED", "EXPIRED"] as const;
export type Status = (typeof STATUSES)[number];

/** Fields never returned to a browser: the workflow's callback token and index keys. */
const INTERNAL = new Set(["pk", "sk", "taskToken", "gsi1pk", "gsi1sk", "gsi2pk", "gsi2sk"]);

export function publicView(item: Record<string, unknown>): Record<string, unknown> {
  return Object.fromEntries(Object.entries(item).filter(([k]) => !INTERNAL.has(k)));
}
