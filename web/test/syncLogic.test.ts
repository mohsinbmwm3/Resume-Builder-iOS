import test from "node:test";
import assert from "node:assert/strict";
import { action, canonical, plan, type LocalDoc } from "../src/lib/syncLogic.ts";

const doc = (over: Partial<LocalDoc> = {}): LocalDoc => ({ collection: "resume", id: "a", stamp: 1000, hash: "h1", data: "{}", placeholder: false, ...over });

test("canonical sorts keys at every level", () => {
  assert.equal(canonical({ b: 1, a: { d: 2, c: [{ z: 1, y: 2 }] } }), '{"a":{"c":[{"y":2,"z":1}],"d":2},"b":1}');
});
test("new documents are sent, unchanged ones are not", () => {
  assert.equal(plan([doc()], {}, 5000).length, 1);
  assert.equal(plan([doc()], { "resume/a": { hash: "h1", stamp: 1000 } }, 5000).length, 0);
});
test("placeholders are never sent unless already synced", () => {
  assert.equal(plan([doc({ placeholder: true })], {}, 5000).length, 0);
});
test("an edit that did not move the stamp is sent as now", () => {
  const out = plan([doc({ hash: "h2" })], { "resume/a": { hash: "h1", stamp: 1000 } }, 5000);
  assert.equal(out[0].stamp, 5000);
});
test("a document gone from the device becomes a deletion", () => {
  const out = plan([], { "resume/a": { hash: "h1", stamp: 1000 } }, 5000);
  assert.deepEqual([out[0].deleted, out[0].id], [true, "a"]);
});
test("remote deletion loses to unsent local edits", () => {
  const remote = { collection: "resume", id: "a", stamp: 2000, deleted: true, data: null };
  assert.equal(action(remote, { stamp: 1000, hash: "h2" }, { hash: "h1", stamp: 1000 }), "keepLocal");
  assert.equal(action(remote, { stamp: 1000, hash: "h1" }, { hash: "h1", stamp: 1000 }), "delete");
});
test("newest write wins", () => {
  const remote = { collection: "resume", id: "a", stamp: 3000, deleted: false, data: "{}" };
  assert.equal(action(remote, { stamp: 2000, hash: "h2" }, { hash: "h1", stamp: 1000 }), "apply");
  assert.equal(action({ ...remote, stamp: 1500 }, { stamp: 2000, hash: "h2" }, { hash: "h1", stamp: 1000 }), "ignore");
});
test("our own change coming back is ignored", () => {
  const remote = { collection: "resume", id: "a", stamp: 1000, deleted: false, data: "{}" };
  assert.equal(action(remote, { stamp: 1000, hash: "h1" }, { hash: "h1", stamp: 1000 }), "ignore");
});
