import test from "node:test";
import assert from "node:assert/strict";
import { setup, fakeIdp, req, parse, NOW } from "./helpers.mjs";

const apple = fakeIdp("https://appleid.apple.com", "a1");
const google = fakeIdp("https://accounts.google.com", "g1");
const idps = { "appleid.apple.com": apple, "googleapis.com": google };

const appleToken = (extra = {}) => apple.mint({ aud: "com.example.app", sub: "apple-user-1", email: "Sam@Example.com", email_verified: "true", ...extra });
const googleToken = (extra = {}) => google.mint({ aud: "google-client-id", sub: "google-user-9", email: "sam@example.com", email_verified: true, name: "Sam Rivera", ...extra });
const auth = (token) => ({ authorization: `Bearer ${token}` });

async function signedIn(s, token = appleToken()) {
  const res = await s.handler(req("POST", "/v1/auth/apple", { idToken: token }));
  assert.equal(res.statusCode, 200, res.body);
  return parse(res);
}

test("apple sign in creates a user and returns tokens", async () => {
  const s = setup({ idps });
  const out = await signedIn(s);
  assert.ok(out.accessToken.startsWith("v2."));
  assert.ok(out.refreshToken.includes("."));
  assert.equal(out.user.email, "sam@example.com");
  const me = parse(await s.handler(req("GET", "/v1/me", undefined, auth(out.accessToken))));
  assert.equal(me.user.id, out.user.id);
  assert.deepEqual(me.providers, ["apple"]);
  assert.equal(me.usage.limit, 4);
});

test("signing in again returns the same user", async () => {
  const s = setup({ idps });
  const a = await signedIn(s);
  const b = await signedIn(s);
  assert.equal(a.user.id, b.user.id);
});

test("google with the same verified email links to the same user", async () => {
  const s = setup({ idps });
  const a = await signedIn(s);
  const res = await s.handler(req("POST", "/v1/auth/google", { idToken: googleToken() }));
  assert.equal(res.statusCode, 200, res.body);
  assert.equal(parse(res).user.id, a.user.id);
  const me = parse(await s.handler(req("GET", "/v1/me", undefined, auth(parse(res).accessToken))));
  assert.deepEqual(me.providers.sort(), ["apple", "google"]);
});

test("unverified email is not used to link accounts", async () => {
  const s = setup({ idps });
  const a = await signedIn(s);
  const res = await s.handler(req("POST", "/v1/auth/google", { idToken: googleToken({ email_verified: false }) }));
  assert.notEqual(parse(res).user.id, a.user.id);
});

test("bad tokens are rejected", async () => {
  const s = setup({ idps });
  const attempts = [
    appleToken({ aud: "someone.else" }),
    appleToken({ exp: NOW - 10 }),
    appleToken({ iss: "https://evil.example" }),
    apple.mint({ aud: "com.example.app", sub: "x" }, { key: fakeIdp().privateKey }), // wrong signing key
    apple.mint({ aud: "com.example.app", sub: "x" }, { kid: "unknown" }),
    "not.a.jwt", ""
  ];
  for (const idToken of attempts) {
    const res = await s.handler(req("POST", "/v1/auth/apple", { idToken }));
    assert.equal(res.statusCode, 401, idToken.slice(0, 20));
  }
});

test("nonce must match when sent", async () => {
  const s = setup({ idps });
  const good = await s.handler(req("POST", "/v1/auth/apple", { idToken: appleToken({ nonce: "abc" }), nonce: "abc" }));
  assert.equal(good.statusCode, 200);
  const bad = await s.handler(req("POST", "/v1/auth/apple", { idToken: appleToken({ nonce: "abc" }), nonce: "zzz" }));
  assert.equal(bad.statusCode, 401);
});

test("sign in is off until audiences are configured", async () => {
  const s = setup({ idps, config: { appleAudiences: [] } });
  const res = await s.handler(req("POST", "/v1/auth/apple", { idToken: appleToken() }));
  assert.equal(res.statusCode, 401);
});

test("refresh tokens rotate and work once", async () => {
  const s = setup({ idps });
  const a = await signedIn(s);
  const r1 = await s.handler(req("POST", "/v1/auth/refresh", { refreshToken: a.refreshToken }));
  assert.equal(r1.statusCode, 200);
  const r2 = await s.handler(req("POST", "/v1/auth/refresh", { refreshToken: a.refreshToken }));
  assert.equal(r2.statusCode, 401);
  const next = parse(r1);
  assert.notEqual(next.refreshToken, a.refreshToken);
  assert.equal((await s.handler(req("POST", "/v1/auth/refresh", { refreshToken: next.refreshToken }))).statusCode, 200);
});

test("logout revokes the refresh token", async () => {
  const s = setup({ idps });
  const a = await signedIn(s);
  await s.handler(req("POST", "/v1/auth/logout", { refreshToken: a.refreshToken }));
  assert.equal((await s.handler(req("POST", "/v1/auth/refresh", { refreshToken: a.refreshToken }))).statusCode, 401);
});

test("deleting the account removes everything and ends the session", async () => {
  const s = setup({ idps });
  const a = await signedIn(s);
  const h = auth(a.accessToken);
  const id = "123e4567-e89b-12d3-a456-426614174000";
  await s.handler(req("POST", "/v1/sync/push", { changes: [{ collection: "resume", id, updatedAt: NOW * 1000, data: { t: 1 } }] }, h));
  const del = await s.handler(req("DELETE", "/v1/account", undefined, h));
  assert.equal(del.statusCode, 200);
  assert.equal(s.db.items.size, 0);
  assert.equal((await s.handler(req("GET", "/v1/me", undefined, h))).statusCode, 401);
  // Signing in again starts a fresh, empty account.
  const again = await signedIn(s);
  assert.notEqual(again.user.id, a.user.id);
});

test("user tokens are required for account routes", async () => {
  const s = setup({ idps });
  assert.equal((await s.handler(req("GET", "/v1/me"))).statusCode, 401);
  assert.equal((await s.handler(req("GET", "/v1/me", undefined, auth("garbage")))).statusCode, 401);
  const dev = parse(await s.handler(req("POST", "/v1/register", { deviceId: "123e4567-e89b-12d3-a456-426614174000" })));
  assert.equal((await s.handler(req("GET", "/v1/me", undefined, auth(dev.token)))).statusCode, 401);
});
