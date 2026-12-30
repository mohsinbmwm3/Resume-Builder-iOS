import test from "node:test";
import assert from "node:assert/strict";
import { createHandler } from "../src/handler.mjs";
import { signToken, verifyToken, validateChat, buildProviders } from "../src/core.mjs";

const SECRET = "x".repeat(40);
const ID = "123e4567-e89b-12d3-a456-426614174000";

function memoryStore() {
  const counts = new Map();
  return {
    async increment(key, limit) {
      const n = counts.get(key) ?? 0;
      if (n >= limit) return 0;
      counts.set(key, n + 1);
      return n + 1;
    },
    async get(key) { return counts.get(key) ?? 0; },
    async refund(key) { counts.set(key, Math.max((counts.get(key) ?? 0) - 1, 0)); }
  };
}

function setup(overrides = {}, fetchFn) {
  const config = {
    tokenSecret: SECRET, providers: [{ name: "a", url: "https://a.example", key: "k", model: "m", dailyLimit: 100 }],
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

const two = [
  { name: "a", url: "https://a.example", key: "ka", model: "m", dailyLimit: 2 },
  { name: "b", url: "https://b.example", key: "kb", model: "m", dailyLimit: 100 }
];
const okBody = (t) => ({ ok: true, status: 200, json: async () => ({ choices: [{ message: { content: t } }] }) });

async function chatWith(h, n = 1) {
  const { token } = JSON.parse((await h(req("/v1/register", { deviceId: ID }))).body);
  const out = [];
  for (let i = 0; i < n; i++) out.push(await h(req("/v1/chat", { prompt: "hi" }, { authorization: `Bearer ${token}` })));
  return out;
}

test("fails over to the next provider on 429", async () => {
  const h = setup({ providers: two, perDeviceDaily: 10 }, async (url) =>
    url.includes("a.example") ? { ok: false, status: 429, json: async () => ({}) } : okBody("from b"));
  const [res] = await chatWith(h);
  assert.equal(res.statusCode, 200);
  assert.deepEqual([JSON.parse(res.body).text, JSON.parse(res.body).provider], ["from b", "b"]);
});

test("fails over on network error and on bad key", async () => {
  let h = setup({ providers: two, perDeviceDaily: 10 }, async (url) => {
    if (url.includes("a.example")) throw new Error("down");
    return okBody("b");
  });
  assert.equal((await chatWith(h))[0].statusCode, 200);
  h = setup({ providers: two, perDeviceDaily: 10 }, async (url) =>
    url.includes("a.example") ? { ok: false, status: 401, json: async () => ({}) } : okBody("b"));
  assert.equal(JSON.parse((await chatWith(h))[0].body).provider, "b");
});

test("provider daily budget moves traffic to the next provider", async () => {
  const calls = [];
  const h = setup({ providers: two, perDeviceDaily: 10 }, async (url) => { calls.push(url); return okBody("x"); });
  const res = await chatWith(h, 4);
  assert.deepEqual(res.map((r) => JSON.parse(r.body).provider), ["a", "a", "b", "b"]);
});

test("all providers failing returns 502, rate limited returns 429", async () => {
  let h = setup({ providers: two }, async () => ({ ok: false, status: 500, json: async () => ({}) }));
  assert.equal((await chatWith(h))[0].statusCode, 502);
  h = setup({ providers: two }, async () => ({ ok: false, status: 429, json: async () => ({}) }));
  assert.equal((await chatWith(h))[0].statusCode, 429);
});

test("a failed provider is skipped while cooling down", async () => {
  const calls = [];
  const h = setup({ providers: two, perDeviceDaily: 10 }, async (url) => {
    calls.push(url);
    return url.includes("a.example") ? { ok: false, status: 429, json: async () => ({}) } : okBody("b");
  });
  await chatWith(h, 2);
  assert.equal(calls.filter((u) => u.includes("a.example")).length, 1);
});

test("buildProviders reads keys, order and legacy variables", () => {
  const list = buildProviders({ GROQ_API_KEY: "g", GEMINI_API_KEY: "m", PROVIDER_ORDER: "groq,gemini", GROQ_MODEL: "x" });
  assert.deepEqual(list.map((p) => p.name), ["groq", "gemini"]);
  assert.equal(list[0].model, "x");
  assert.deepEqual(buildProviders({}), []);
  const legacy = buildProviders({ UPSTREAM_KEY: "k", UPSTREAM_URL: "https://u", UPSTREAM_MODEL: "m" });
  assert.equal(legacy[0].name, "default");
});

test("out-of-credit and retired-model providers are skipped without causing a 429", async () => {
  const calls = [];
  const h = setup({ providers: two, perDeviceDaily: 10 }, async (url) => {
    calls.push(url);
    if (url.includes("a.example")) return { ok: false, status: 429, text: async () => "You have no credits remaining", json: async () => ({}) };
    return okBody("b");
  });
  const res = await chatWith(h, 3);
  assert.ok(res.every((r) => r.statusCode === 200));
  assert.equal(calls.filter((u) => u.includes("a.example")).length, 1);

  const h2 = setup({ providers: [two[0]] }, async () => ({ ok: false, status: 429, text: async () => "insufficient_quota", json: async () => ({}) }));
  assert.equal((await chatWith(h2))[0].statusCode, 502);
});

test("responses report usage, and /v1/usage reads it without using a call", async () => {
  const h = setup({ perDeviceDaily: 5 });
  const { token } = JSON.parse((await h(req("/v1/register", { deviceId: ID }))).body);
  const headers = { authorization: `Bearer ${token}` };
  const r1 = JSON.parse((await h(req("/v1/chat", { prompt: "hi" }, headers))).body);
  assert.deepEqual([r1.usage.used, r1.usage.limit, r1.usage.remaining], [1, 5, 4]);
  assert.ok(!Number.isNaN(Date.parse(r1.usage.resetsAt)));
  const u = JSON.parse((await h(req("/v1/usage", undefined, headers, "GET"))).body).usage;
  assert.equal(u.used, 1);
  const again = JSON.parse((await h(req("/v1/usage", undefined, headers, "GET"))).body).usage;
  assert.equal(again.used, 1);
  assert.equal((await h(req("/v1/usage", undefined, {}, "GET"))).statusCode, 401);
});

test("hitting the daily limit reports it, and failed requests are refunded", async () => {
  const h = setup({ perDeviceDaily: 1 }, async () => ({ ok: false, status: 500, text: async () => "", json: async () => ({}) }));
  const { token } = JSON.parse((await h(req("/v1/register", { deviceId: ID }))).body);
  const headers = { authorization: `Bearer ${token}` };
  const failed = await h(req("/v1/chat", { prompt: "hi" }, headers));
  assert.equal(failed.statusCode, 502);
  assert.equal(JSON.parse(failed.body).usage.used, 0);   // refunded

  const h2 = setup({ perDeviceDaily: 1 });
  const { token: t2 } = JSON.parse((await h2(req("/v1/register", { deviceId: ID }))).body);
  const hd = { authorization: `Bearer ${t2}` };
  assert.equal((await h2(req("/v1/chat", { prompt: "a" }, hd))).statusCode, 200);
  const blocked = await h2(req("/v1/chat", { prompt: "b" }, hd));
  assert.equal(blocked.statusCode, 429);
  assert.equal(JSON.parse(blocked.body).usage.remaining, 0);
});
