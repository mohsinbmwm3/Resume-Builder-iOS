// Checks sync end to end against a deployed backend, without Apple or Google.
//
//   TOKEN_SECRET=<the Lambda's TOKEN_SECRET> node scripts/smoke.mjs https://<function-url>
//
// First create a test user in the data table (DynamoDB > Explore items > Create item > JSON view).
// Run the script once without TOKEN_SECRET to print the item to paste. The secret stays on your machine.
import { randomUUID } from "node:crypto";
import { signSession } from "../src/auth.mjs";

const base = (process.argv[2] ?? "").replace(/\/$/, "");
const userId = process.argv[3] ?? "00000000-0000-4000-8000-000000000001";
if (!base) { console.error("Usage: node scripts/smoke.mjs <function-url> [test-user-id]"); process.exit(1); }

if (!process.env.TOKEN_SECRET) {
  console.log("Create this item in the data table, then run again with TOKEN_SECRET set:\n");
  console.log(JSON.stringify({
    pk: { S: `USER#${userId}` }, sk: { S: "PROFILE" }, userId: { S: userId },
    email: { S: "smoke@example.com" }, name: { S: "Smoke test" }, createdAt: { S: new Date().toISOString() },
    docCount: { N: "0" }, providers: { L: [] }
  }, null, 2));
  process.exit(0);
}

const token = signSession(userId, process.env.TOKEN_SECRET, Math.floor(Date.now() / 1000), 600);
const headers = { authorization: `Bearer ${token}`, "content-type": "application/json" };
let failed = 0;
const check = (name, ok, detail = "") => { console.log(`${ok ? "PASS" : "FAIL"}  ${name}${ok ? "" : "  " + detail}`); if (!ok) failed++; };
const call = async (method, path, body) => {
  const res = await fetch(base + path, { method, headers, body: body && JSON.stringify(body) });
  return { status: res.status, json: await res.json().catch(() => ({})) };
};

const me = await call("GET", "/v1/me");
check("signed in as the test user", me.status === 200, JSON.stringify(me.json));
if (me.status !== 200) process.exit(1);

const id = randomUUID();
const now = Date.now();
const push = await call("POST", "/v1/sync/push", { changes: [{ collection: "resume", id, updatedAt: now, data: { title: "Smoke test" } }] });
check("push accepted (table write + IAM)", push.status === 200 && push.json.accepted?.length === 1, JSON.stringify(push.json));

const pull = await call("GET", "/v1/sync/pull?cursor=0");
check("pull returns it (byRev index)", pull.status === 200 && pull.json.changes?.some((c) => c.id === id), JSON.stringify(pull.json));

const stale = await call("POST", "/v1/sync/push", { changes: [{ collection: "resume", id, updatedAt: now - 5000, data: { title: "Old" } }] });
check("older write is a conflict", stale.json.conflicts?.length === 1, JSON.stringify(stale.json));

const del = await call("POST", "/v1/sync/push", { changes: [{ collection: "resume", id, updatedAt: now + 10, deleted: true }] });
check("delete accepted", del.json.accepted?.length === 1, JSON.stringify(del.json));

const ai = await call("POST", "/v1/ai/run", { task: "fix_grammar", text: "i has led a team" });
check("AI task answers", ai.status === 200 && typeof ai.json.text === "string", JSON.stringify(ai.json));
check("usage counted for the user", ai.json.usage?.lifetime >= 1, JSON.stringify(ai.json.usage));

const gone = await call("DELETE", "/v1/account");
check("account deleted (clean up)", gone.status === 200, JSON.stringify(gone.json));
console.log(failed ? `\n${failed} check(s) failed.` : "\nAll checks passed.");
process.exit(failed ? 1 : 0);
