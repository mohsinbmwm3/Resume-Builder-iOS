import test from "node:test";
import assert from "node:assert/strict";
import { setup, fakeIdp, req, parse } from "./helpers.mjs";
import { toLines, plain, validateTask, TASKS } from "../src/tasks.mjs";

const apple = fakeIdp("https://appleid.apple.com", "a1");
const idps = { "appleid.apple.com": apple };
const DEVICE = "123e4567-e89b-12d3-a456-426614174000";

const answer = (content) => async () => ({ ok: true, status: 200, json: async () => ({ choices: [{ message: { content } }] }) });

async function deviceHeaders(s) {
  const out = parse(await s.handler(req("POST", "/v1/register", { deviceId: DEVICE })));
  return { authorization: `Bearer ${out.token}` };
}
async function userHeaders(s) {
  const t = apple.mint({ aud: "com.example.app", sub: "u", email: "u@example.com", email_verified: true });
  const out = parse(await s.handler(req("POST", "/v1/auth/apple", { idToken: t })));
  return { authorization: `Bearer ${out.accessToken}` };
}

test("bullets_from_speech returns clean lines", async () => {
  const s = setup({ idps, ai: answer("- Led a team of 5 engineers\n2. Cut load time by 30%\n\n**Shipped** the redesign") });
  const h = await deviceHeaders(s);
  const res = parse(await s.handler(req("POST", "/v1/ai/run", { task: "bullets_from_speech", text: "i led five engineers and cut load time" }, h)));
  assert.deepEqual(res.lines, ["Led a team of 5 engineers", "Cut load time by 30%", "Shipped the redesign"]);
  assert.equal(res.usage.used, 1);
});

test("prompts carry the no invention rule and the user's text", async () => {
  let sent;
  const s = setup({ idps, ai: async (url, init) => { sent = JSON.parse(init.body); return { ok: true, status: 200, json: async () => ({ choices: [{ message: { content: "ok" } }] }) }; } });
  const h = await deviceHeaders(s);
  await s.handler(req("POST", "/v1/ai/run", { task: "tailor_bullet", text: "Built a GraphQL API", jobDescription: "Needs GraphQL and Kubernetes" }, h));
  assert.match(sent.messages[0].content, /Never invent/);
  assert.match(sent.messages[1].content, /Built a GraphQL API/);
  assert.match(sent.messages[1].content, /Kubernetes/);
});

test("task validation", async () => {
  const s = setup({ idps });
  const h = await deviceHeaders(s);
  const bad = [
    { task: "nope", text: "x" }, { task: "improve" }, { task: "improve", text: "   " },
    { task: "tailor_bullet", text: "x" }, { task: "cover_letter", context: "c" }
  ];
  for (const body of bad) assert.equal((await s.handler(req("POST", "/v1/ai/run", body, h))).statusCode, 400, JSON.stringify(body));
  assert.equal((await s.handler(req("POST", "/v1/ai/run", { task: "improve", text: "x" }))).statusCode, 401);
  assert.equal(validateTask({ task: "improve", text: "y".repeat(9000) }).input.text.length, 4000);
  for (const name of Object.keys(TASKS)) assert.ok(TASKS[name].ask({ text: "t", context: "c", jobDescription: "j", tone: "" }).length > 10, name);
});

test("devices and signed in users have different daily limits and lifetime counts", async () => {
  const s = setup({ idps });
  const d = await deviceHeaders(s);
  const call = (h) => s.handler(req("POST", "/v1/ai/run", { task: "improve", text: "hi" }, h));
  assert.equal((await call(d)).statusCode, 200);
  assert.equal((await call(d)).statusCode, 200);
  assert.equal((await call(d)).statusCode, 429);

  const u = await userHeaders(s);
  for (let i = 0; i < 4; i++) assert.equal((await call(u)).statusCode, 200);
  assert.equal((await call(u)).statusCode, 429);
  const usage = parse(await s.handler(req("GET", "/v1/usage", undefined, u))).usage;
  assert.equal(usage.limit, 4);
  assert.equal(usage.used, 4);
  assert.equal(usage.lifetime, 4);
});

test("failed provider calls are refunded, including the lifetime count", async () => {
  const s = setup({ idps, ai: async () => ({ ok: false, status: 500, text: async () => "boom" }) });
  const u = await userHeaders(s);
  const res = await s.handler(req("POST", "/v1/ai/run", { task: "improve", text: "hi" }, u));
  assert.equal(res.statusCode, 502);
  const usage = parse(await s.handler(req("GET", "/v1/usage", undefined, u))).usage;
  assert.equal(usage.used, 0);
  assert.equal(usage.lifetime, 0);
});

test("old chat endpoint still works for devices", async () => {
  const s = setup({ idps });
  const h = await deviceHeaders(s);
  const res = parse(await s.handler(req("POST", "/v1/chat", { prompt: "hi", instructions: "be brief" }, h)));
  assert.equal(res.text, "Hello");
  assert.equal(res.usage.limit, 2);
});

test("line and markdown helpers", () => {
  assert.deepEqual(toLines("• a\n- b\n3) c\n\n"), ["a", "b", "c"]);
  assert.equal(toLines("1. a\n2. b\n3. c\n4. d\n5. e\n6. f\n7. g", { bullets: true }).length, 6);
  assert.equal(plain("## Title\n**bold** text"), "Title\nbold text");
});
