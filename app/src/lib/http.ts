import type { LambdaFunctionURLEvent, LambdaFunctionURLResult } from "aws-lambda";

export class HttpError extends Error {
  constructor(
    public readonly status: number,
    message: string,
  ) {
    super(message);
  }
}

export function json(status: number, body: unknown): LambdaFunctionURLResult {
  return {
    statusCode: status,
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  };
}

export function parseJsonBody(event: LambdaFunctionURLEvent): Record<string, unknown> {
  if (!event.body) throw new HttpError(400, "Request body is required");
  const raw = event.isBase64Encoded ? Buffer.from(event.body, "base64").toString("utf8") : event.body;
  try {
    const parsed: unknown = JSON.parse(raw);
    if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
      throw new Error("not an object");
    }
    return parsed as Record<string, unknown>;
  } catch {
    throw new HttpError(400, "Body must be a JSON object");
  }
}

/**
 * Wraps a handler so expected errors become clean JSON responses and
 * unexpected ones are logged (for the alarm) but never leak details.
 */
export function withErrors(
  fn: (event: LambdaFunctionURLEvent) => Promise<LambdaFunctionURLResult>,
): (event: LambdaFunctionURLEvent) => Promise<LambdaFunctionURLResult> {
  return async (event) => {
    try {
      return await fn(event);
    } catch (err) {
      if (err instanceof HttpError) return json(err.status, { error: err.message });
      console.error("Unhandled error", err);
      return json(500, { error: "Internal error" });
    }
  };
}
