import { createRemoteJWKSet, jwtVerify } from "jose";
import type { LambdaFunctionURLEvent } from "aws-lambda";
import { HttpError } from "./http.js";

export type Group = "student" | "staff";

export interface Caller {
  /** Cognito username (a UUID, since sign-in is by email). */
  username: string;
  groups: Group[];
}

const region = process.env.AWS_REGION!;
const userPoolId = process.env.USER_POOL_ID!;
const clientId = process.env.CLIENT_ID!;

const issuer = `https://cognito-idp.${region}.amazonaws.com/${userPoolId}`;

// Fetched once per container and cached by jose.
const jwks = createRemoteJWKSet(new URL(`${issuer}/.well-known/jwks.json`));

/**
 * Verifies the Cognito *access* token from `Authorization: Bearer <token>`
 * and requires membership in one of `allowed`.
 *
 * Access tokens carry no `aud`; Cognito puts the app client in `client_id`,
 * so that's checked by hand.
 */
export async function requireCaller(event: LambdaFunctionURLEvent, allowed: Group[]): Promise<Caller> {
  const header = event.headers?.authorization ?? event.headers?.Authorization;
  const token = header?.startsWith("Bearer ") ? header.slice(7) : undefined;
  if (!token) throw new HttpError(401, "Missing bearer token");

  let payload;
  try {
    ({ payload } = await jwtVerify(token, jwks, { issuer, algorithms: ["RS256"] }));
  } catch {
    throw new HttpError(401, "Invalid or expired token");
  }

  if (payload.token_use !== "access") throw new HttpError(401, "Access token required");
  if (payload.client_id !== clientId) throw new HttpError(401, "Token issued for a different client");

  const username = typeof payload.username === "string" ? payload.username : undefined;
  if (!username) throw new HttpError(401, "Token has no username");

  const rawGroups = payload["cognito:groups"];
  const groups = (Array.isArray(rawGroups) ? rawGroups : []).filter(
    (g): g is Group => g === "student" || g === "staff",
  );

  if (!groups.some((g) => allowed.includes(g))) {
    throw new HttpError(403, "Not permitted for this action");
  }

  return { username, groups };
}
