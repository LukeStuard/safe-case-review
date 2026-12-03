/**
 * Sign-in with Cognito managed login: OAuth 2.0 authorization code flow
 * with PKCE, written out by hand (no auth library) so every step is visible.
 *
 *   1. signIn(): make a random verifier, send its SHA-256 (the "challenge")
 *      to Cognito's /oauth2/authorize, and redirect there.
 *   2. Cognito shows its login page, then redirects back to us with ?code=.
 *   3. completeSignIn(): exchange the code plus the original verifier at
 *      /oauth2/token. Cognito checks that the verifier hashes to the
 *      challenge, so a stolen code is useless on its own.
 *
 * Tokens live in sessionStorage: they survive a page reload but not closing
 * the tab, and there's no refresh token handling. Sessions end after an hour.
 * The browser never verifies tokens; every API call is verified server-side.
 */

import { config } from "./config";

const VERIFIER = "scr.pkce_verifier";
const STATE = "scr.oauth_state";
const SESSION = "scr.session";

export interface Session {
  accessToken: string;
  idToken: string;
  expiresAt: number; // epoch ms
  name: string;
  email: string;
  groups: string[];
}

function base64url(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function randomString(byteLength = 32): string {
  return base64url(crypto.getRandomValues(new Uint8Array(byteLength)));
}

async function sha256(text: string): Promise<Uint8Array> {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
}

/** Reads claims for display only. Signature checks happen on the server. */
function decodeClaims(jwt: string): Record<string, unknown> {
  const payload = jwt.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
  const json = decodeURIComponent(
    Array.from(atob(payload), (c) => "%" + c.charCodeAt(0).toString(16).padStart(2, "0")).join(""),
  );
  return JSON.parse(json) as Record<string, unknown>;
}

const redirectUri = () => `${window.location.origin}/`;

export async function signIn(): Promise<void> {
  const { authDomain, clientId } = config();
  const verifier = randomString();
  const state = randomString(16);
  sessionStorage.setItem(VERIFIER, verifier);
  sessionStorage.setItem(STATE, state);

  const params = new URLSearchParams({
    response_type: "code",
    client_id: clientId,
    redirect_uri: redirectUri(),
    scope: "openid email profile",
    state,
    code_challenge_method: "S256",
    code_challenge: base64url(await sha256(verifier)),
  });
  window.location.assign(`${authDomain}/oauth2/authorize?${params}`);
}

/** If the URL holds ?code= from Cognito, trade it for tokens. Returns true if it did. */
export async function completeSignIn(): Promise<boolean> {
  const url = new URL(window.location.href);
  const code = url.searchParams.get("code");
  if (!code) return false;

  const state = url.searchParams.get("state");
  const expectedState = sessionStorage.getItem(STATE);
  const verifier = sessionStorage.getItem(VERIFIER);
  sessionStorage.removeItem(STATE);
  sessionStorage.removeItem(VERIFIER);

  // Clean the code out of the address bar either way.
  window.history.replaceState(null, "", "/");

  if (!state || state !== expectedState || !verifier) {
    throw new Error("Sign-in response didn't match this browser session. Please sign in again.");
  }

  const { authDomain, clientId } = config();
  const res = await fetch(`${authDomain}/oauth2/token`, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "authorization_code",
      client_id: clientId,
      code,
      redirect_uri: redirectUri(),
      code_verifier: verifier,
    }),
  });
  if (!res.ok) throw new Error(`Sign-in failed (${res.status})`);

  const tokens = (await res.json()) as { access_token: string; id_token: string; expires_in: number };
  const claims = decodeClaims(tokens.id_token);
  const session: Session = {
    accessToken: tokens.access_token,
    idToken: tokens.id_token,
    expiresAt: Date.now() + tokens.expires_in * 1000,
    name: String(claims.name ?? claims.email ?? ""),
    email: String(claims.email ?? ""),
    groups: Array.isArray(claims["cognito:groups"]) ? (claims["cognito:groups"] as string[]) : [],
  };
  sessionStorage.setItem(SESSION, JSON.stringify(session));
  return true;
}

export function currentSession(): Session | undefined {
  const raw = sessionStorage.getItem(SESSION);
  if (!raw) return undefined;
  const session = JSON.parse(raw) as Session;
  // Treat tokens within a minute of expiry as expired.
  if (session.expiresAt - 60_000 < Date.now()) {
    sessionStorage.removeItem(SESSION);
    return undefined;
  }
  return session;
}

export function signOut(): void {
  const { authDomain, clientId } = config();
  sessionStorage.removeItem(SESSION);
  const params = new URLSearchParams({ client_id: clientId, logout_uri: redirectUri() });
  window.location.assign(`${authDomain}/logout?${params}`);
}
