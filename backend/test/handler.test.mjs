import test from "node:test";
import assert from "node:assert/strict";
import { createHandler } from "../src/handler.mjs";
import { signToken, verifyToken, validateChat } from "../src/core.mjs";

const SECRET = "x".repeat(40);
const ID = "123e4567-e89b-12d3-a456-426614174000";

function memoryStore() {
  const counts = new Map();
  return {
    async increment(key, limit) {
      const n = counts.get(key) ?? 0;
      if (n >= limit) return false;
      counts.set(key, n + 1);
      return true;
    }
  };
}

function setup(overrides = {}, fetchFn) {
  const config = {
    tokenSecret: SECRET, upstreamUrl: "https://up.example/v1", upstreamKey: "k", upstreamModel: "m",
    perDeviceDaily: 2, globalDaily: 100, registerPerIpPerDay: 2, ...overrides
  };
  const fakeFetch = fetchFn ?? (async () => ({
    ok: true, status: 200,
    json: async () => ({ choices: [{ message: { content: "Hello" } }] })
  }));
  return createHandler({ store: memoryStore(), fetchFn: fakeFetch, config, now: () => 1_800_000_000 });
}

const req = (path, body, headers = {}, method = "POST") => ({
  rawPath: path, requestContext: { http: { method, sourceIp: "1.2.3.4" } },
  headers, body: body === undefined ? undefined : JSON.stringify(body)
});

test("token round trip, tamper and expiry", () => {
  const t = signToken(ID, SECRET, 1000);
  assert.equal(verifyToken(t, SECRET, 1000), ID);
  assert.equal(verifyToken(t + "a", SECRET, 1000), null);
  assert.equal(verifyToken(t, "y".repeat(40), 1000), null);
  assert.equal(verifyToken(t, SECRET, 1000 + 400 * 86400), null);
  assert.equal(verifyToken("garbage", SECRET, 1000), null);
});

test("validateChat", () => {
  assert.equal(validateChat({ prompt: "hi" }).ok, true);
  assert.equal(validateChat({ prompt: "" }).ok, false);
  assert.equal(validateChat({ prompt: "x".repeat(9001) }).ok, false);
  assert.equal(validateChat(null).ok, false);
});

test("health", async () => {
  const h = setup();
  assert.equal((await h(req("/health", undefined, {}, "GET"))).statusCode, 200);
});

test("register rejects bad id and limits per ip", async () => {
  const h = setup();
  assert.equal((await h(req("/v1/register", { deviceId: "nope" }))).statusCode, 400);
  assert.equal((await h(req("/v1/register", { deviceId: ID }))).statusCode, 200);
  assert.equal((await h(req("/v1/register", { deviceId: ID }))).statusCode, 200);
  assert.equal((await h(req("/v1/register", { deviceId: ID }))).statusCode, 429);
});

test("chat needs a token", async () => {
  const h = setup();
  assert.equal((await h(req("/v1/chat", { prompt: "hi" }))).statusCode, 401);
});

test("chat works, then hits the per-device limit", async () => {
  const h = setup();
  const { token } = JSON.parse((await h(req("/v1/register", { deviceId: ID }))).body);
  const headers = { authorization: `Bearer ${token}` };
  const ok = await h(req("/v1/chat", { instructions: "be brief", prompt: "hi" }, headers));
  assert.equal(ok.statusCode, 200);
  assert.equal(JSON.parse(ok.body).text, "Hello");
  assert.equal((await h(req("/v1/chat", { prompt: "hi" }, headers))).statusCode, 200);
  assert.equal((await h(req("/v1/chat", { prompt: "hi" }, headers))).statusCode, 429);
});

test("global cap stops everyone", async () => {
  const h = setup({ globalDaily: 1, perDeviceDaily: 10 });
  const { token } = JSON.parse((await h(req("/v1/register", { deviceId: ID }))).body);
  const headers = { authorization: `Bearer ${token}` };
  assert.equal((await h(req("/v1/chat", { prompt: "a" }, headers))).statusCode, 200);
  assert.equal((await h(req("/v1/chat", { prompt: "b" }, headers))).statusCode, 429);
});

test("upstream failures are mapped, and the provider key never leaks", async () => {
  const h = setup({}, async () => ({ ok: false, status: 500, json: async () => ({}) }));
  const { token } = JSON.parse((await h(req("/v1/register", { deviceId: ID }))).body);
  const res = await h(req("/v1/chat", { prompt: "hi" }, { authorization: `Bearer ${token}` }));
  assert.equal(res.statusCode, 502);
  assert.ok(!res.body.includes("\"k\""));
});

test("unknown route", async () => {
  assert.equal((await setup()(req("/nope", {}))).statusCode, 404);
});
