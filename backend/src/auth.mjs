import { createHash, createHmac, createPublicKey, randomBytes, randomUUID, timingSafeEqual, verify } from "node:crypto";

export const ACCESS_TTL = 3600;               // seconds
export const REFRESH_TTL = 90 * 86400;        // seconds

const b64 = (s) => Buffer.from(s).toString("base64url");
const sessionKey = (secret) => `${secret}:session`;

/** Short lived access token for a signed in user. Stateless: `v2.<payload>.<signature>`. */
export function signSession(userId, secret, nowSeconds, ttl = ACCESS_TTL) {
  const payload = b64(JSON.stringify({ sub: userId, exp: nowSeconds + ttl }));
  const sig = createHmac("sha256", sessionKey(secret)).update(`v2.${payload}`).digest("base64url");
  return `v2.${payload}.${sig}`;
}

/** Returns the user id for a genuine, unexpired access token, else null. */
export function verifySession(token, secret, nowSeconds) {
  if (typeof token !== "string") return null;
  const parts = token.split(".");
  if (parts.length !== 3 || parts[0] !== "v2") return null;
  const expected = createHmac("sha256", sessionKey(secret)).update(`v2.${parts[1]}`).digest("base64url");
  const a = Buffer.from(parts[2]);
  const b = Buffer.from(expected);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
  try {
    const { sub, exp } = JSON.parse(Buffer.from(parts[1], "base64url").toString());
    if (typeof sub !== "string" || !Number.isFinite(exp) || exp < nowSeconds) return null;
    return sub;
  } catch { return null; }
}

export const sha256Hex = (s) => createHash("sha256").update(s).digest("hex");

/** Refresh tokens are `<userId>.<random>`. Only the hash of the random part is stored. */
export function newRefreshToken(userId) {
  const secret = randomBytes(32).toString("base64url");
  return { token: `${userId}.${secret}`, hash: sha256Hex(secret) };
}

export function parseRefreshToken(token) {
  if (typeof token !== "string") return null;
  const i = token.indexOf(".");
  if (i < 1) return null;
  const userId = token.slice(0, i);
  const secret = token.slice(i + 1);
  if (!secret || secret.length > 100 || userId.length > 64) return null;
  return { userId, hash: sha256Hex(secret) };
}

export const newUserId = () => randomUUID();

// MARK: Apple and Google identity tokens

const PROVIDERS = {
  apple: { issuers: ["https://appleid.apple.com"], jwks: "https://appleid.apple.com/auth/keys" },
  google: { issuers: ["https://accounts.google.com", "accounts.google.com"], jwks: "https://www.googleapis.com/oauth2/v3/certs" }
};

const jwksCache = new Map(); // provider -> { keys, at }

async function loadKeys(provider, fetchFn, now, force) {
  const cached = jwksCache.get(provider);
  if (!force && cached && now - cached.at < 3600) return cached.keys;
  const res = await fetchFn(PROVIDERS[provider].jwks, { signal: AbortSignal.timeout(5000) });
  if (!res.ok) throw new Error(`jwks ${provider} ${res.status}`);
  const keys = (await res.json()).keys ?? [];
  jwksCache.set(provider, { keys, at: now });
  return keys;
}

export function clearKeyCache() { jwksCache.clear(); }

/**
 * Checks an Apple or Google identity token: signature (RS256 against the provider's public keys),
 * issuer, audience, expiry and, when given, the nonce.
 * Returns { sub, email, emailVerified, name } or throws an Error with a safe message.
 */
export async function verifyIdToken(idToken, { provider, audiences, nonce, fetchFn = fetch, now }) {
  const cfg = PROVIDERS[provider];
  if (!cfg) throw new Error("Unknown provider.");
  if (!audiences?.length) throw new Error(`${provider} sign-in is not configured.`);
  if (typeof idToken !== "string" || idToken.length > 4000) throw new Error("Invalid token.");
  const parts = idToken.split(".");
  if (parts.length !== 3) throw new Error("Invalid token.");

  let header, claims;
  try {
    header = JSON.parse(Buffer.from(parts[0], "base64url").toString());
    claims = JSON.parse(Buffer.from(parts[1], "base64url").toString());
  } catch { throw new Error("Invalid token."); }
  if (header.alg !== "RS256" || !header.kid) throw new Error("Invalid token.");

  let keys = await loadKeys(provider, fetchFn, now, false);
  let jwk = keys.find((k) => k.kid === header.kid);
  if (!jwk) { keys = await loadKeys(provider, fetchFn, now, true); jwk = keys.find((k) => k.kid === header.kid); }
  if (!jwk) throw new Error("Invalid token.");

  const ok = verify("RSA-SHA256", Buffer.from(`${parts[0]}.${parts[1]}`),
    createPublicKey({ key: jwk, format: "jwk" }), Buffer.from(parts[2], "base64url"));
  if (!ok) throw new Error("Invalid token.");

  if (!cfg.issuers.includes(claims.iss)) throw new Error("Invalid token.");
  const aud = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
  if (!aud.some((a) => audiences.includes(a))) throw new Error("Invalid token.");
  if (!Number.isFinite(claims.exp) || claims.exp < now) throw new Error("Token expired.");
  if (!claims.sub || typeof claims.sub !== "string") throw new Error("Invalid token.");

  if (nonce) {
    // Apple sign-in often sends the SHA-256 of the nonce, Google sends it as is. Accept both.
    if (claims.nonce !== nonce && claims.nonce !== sha256Hex(nonce)) throw new Error("Invalid token.");
  }
  return {
    sub: claims.sub,
    email: typeof claims.email === "string" ? claims.email.toLowerCase() : "",
    emailVerified: claims.email_verified === true || claims.email_verified === "true",
    name: typeof claims.name === "string" ? claims.name : ""
  };
}
