import test from "node:test";
import assert from "node:assert/strict";
import { setup, fakeIdp, req, parse, NOW } from "./helpers.mjs";

const apple = fakeIdp("https://appleid.apple.com", "a1");
const idps = { "appleid.apple.com": apple };
const ID1 = "123e4567-e89b-12d3-a456-426614174001";
const ID2 = "123e4567-e89b-12d3-a456-426614174002";
const MS = NOW * 1000;

async function user(s, sub = "u1") {
  const t = apple.mint({ aud: "com.example.app", sub, email: `${sub}@example.com`, email_verified: true });
  const out = parse(await s.handler(req("POST", "/v1/auth/apple", { idToken: t })));
  return { authorization: `Bearer ${out.accessToken}` };
}
const push = (s, h, changes) => s.handler(req("POST", "/v1/sync/push", { changes }, h));
const pull = async (s, h, cursor = 0, limit) =>
  parse(await s.handler(req("GET", "/v1/sync/pull", undefined, h, { cursor: String(cursor), ...(limit ? { limit: String(limit) } : {}) })));
const doc = (id, updatedAt, data = { title: "A" }, extra = {}) => ({ collection: "resume", id, updatedAt, data, ...extra });

test("push then pull on another device", async () => {
  const s = setup({ idps });
  const h = await user(s);
  const res = parse(await push(s, h, [doc(ID1, MS, { title: "One" }), doc(ID2, MS + 1, { title: "Two" })]));
  assert.equal(res.accepted.length, 2);
  assert.equal(res.conflicts.length, 0);
  const got = await pull(s, h, 0);
  assert.equal(got.changes.length, 2);
  assert.deepEqual(got.changes.map((c) => c.data.title).sort(), ["One", "Two"]);
  assert.equal(got.hasMore, false);
  assert.ok(got.cursor > 0);
  assert.equal((await pull(s, h, got.cursor)).changes.length, 0);
});

test("newer write wins and an older write comes back as a conflict", async () => {
  const s = setup({ idps });
  const h = await user(s);
  await push(s, h, [doc(ID1, MS + 100, { title: "New" })]);
  const res = parse(await push(s, h, [doc(ID1, MS + 50, { title: "Old" })]));
  assert.equal(res.accepted.length, 0);
  assert.equal(res.conflicts[0].data.title, "New");
  const later = parse(await push(s, h, [doc(ID1, MS + 200, { title: "Newest" })]));
  assert.equal(later.accepted.length, 1);
  assert.equal((await pull(s, h, 0)).changes[0].data.title, "Newest");
});

test("deletes sync as tombstones", async () => {
  const s = setup({ idps });
  const h = await user(s);
  await push(s, h, [doc(ID1, MS)]);
  const before = (await pull(s, h, 0)).cursor;
  await push(s, h, [{ collection: "resume", id: ID1, updatedAt: MS + 10, deleted: true }]);
  const got = await pull(s, h, before);
  assert.equal(got.changes.length, 1);
  assert.equal(got.changes[0].deleted, true);
  assert.equal(got.changes[0].data, null);
  const item = [...s.db.items.values()].find((i) => i.sk?.startsWith("DOC#"));
  assert.ok(item.expiresAt > NOW);
});

test("pull pages through changes", async () => {
  const s = setup({ idps });
  const h = await user(s);
  const ids = Array.from({ length: 5 }, (_, i) => `123e4567-e89b-12d3-a456-42661417410${i}`);
  await push(s, h, ids.map((id, i) => doc(id, MS + i)));
  const first = await pull(s, h, 0, 2);
  assert.equal(first.changes.length, 2);
  assert.equal(first.hasMore, true);
  const second = await pull(s, h, first.cursor, 2);
  const third = await pull(s, h, second.cursor, 2);
  assert.equal(third.changes.length, 1);
  assert.equal(third.hasMore, false);
  const seen = new Set([...first.changes, ...second.changes, ...third.changes].map((c) => c.id));
  assert.equal(seen.size, 5);
});

test("users never see each other's documents", async () => {
  const s = setup({ idps });
  const a = await user(s, "a");
  const b = await user(s, "b");
  await push(s, a, [doc(ID1, MS)]);
  assert.equal((await pull(s, b, 0)).changes.length, 0);
  await push(s, b, [doc(ID1, MS + 5, { title: "B" })]);
  assert.equal((await pull(s, a, 0)).changes[0].data.title, "A");
});

test("validation", async () => {
  const s = setup({ idps });
  const h = await user(s);
  const bad = [
    [{ collection: "nope", id: ID1, updatedAt: MS, data: {} }],
    [{ collection: "resume", id: "not-a-uuid", updatedAt: MS, data: {} }],
    [{ collection: "resume", id: ID1, updatedAt: "yesterday", data: {} }],
    [{ collection: "resume", id: ID1, updatedAt: MS }],
    [doc(ID1, MS), doc(ID1, MS + 1)],
    [doc(ID1, MS, { big: "x".repeat(310_000) })],
    Array.from({ length: 51 }, (_, i) => doc(`123e4567-e89b-12d3-a456-4266141741${String(i).padStart(2, "0")}`, MS))
  ];
  for (const changes of bad) assert.equal((await push(s, h, changes)).statusCode, 400, JSON.stringify(changes).slice(0, 60));
});

test("a far future updatedAt cannot lock a document", async () => {
  const s = setup({ idps });
  const h = await user(s);
  await push(s, h, [doc(ID1, MS * 2, { title: "Future" })]);
  const res = parse(await push(s, h, [doc(ID1, MS + 10 * 60_000, { title: "Real" })]));
  assert.equal(res.accepted.length, 1);
});

test("document limit per user", async () => {
  const s = setup({ idps });
  const h = await user(s);
  const profile = [...s.db.items.values()].find((i) => i.sk === "PROFILE");
  profile.docCount = 5000;
  const res = parse(await push(s, h, [doc(ID1, MS)]));
  assert.equal(res.accepted.length, 0);
  assert.equal(res.conflicts[0].error, "limit");
});

test("sync needs a signed in user", async () => {
  const s = setup({ idps });
  assert.equal((await push(s, {}, [doc(ID1, MS)])).statusCode, 401);
  assert.equal((await s.handler(req("GET", "/v1/sync/pull"))).statusCode, 401);
});
