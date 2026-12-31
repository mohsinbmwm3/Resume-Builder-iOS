import { useSyncExternalStore } from "react";
import { auth } from "./auth";
import { serverMessage } from "./api";
import { store } from "./store";
import { COLLECTIONS, type Collection, type Doc } from "./types";
import { isoOf, msOf, uuid } from "./util";
import { action, canonical, comparisonStamp, docKey, key, plan, sha256, type Incoming, type LedgerEntry, type LocalDoc, type Outgoing } from "./syncLogic";

const MAX_DOC_BYTES = 280_000;
type Status = "idle" | "syncing" | "failed";
let status: Status = "idle";
let message: string | null = null;
let note: string | null = null;
let lastSync = 0;
let ver = 0;
const listeners = new Set<() => void>();
const emit = () => { ver++; listeners.forEach((l) => l()); };

const k = (name: string, user: string) => `rb.sync.${name}.${user}`;
const readJson = <T,>(name: string, user: string, fallback: T): T => { try { return JSON.parse(localStorage.getItem(k(name, user)) ?? "null") ?? fallback; } catch { return fallback; } };
const write = (name: string, user: string, v: unknown) => { try { localStorage.setItem(k(name, user), JSON.stringify(v)); } catch { /* ignore */ } };

export const sync = {
  get status() { return status; },
  get message() { return message; },
  get note() { return note; },
  get lastSync() { return lastSync; },
  get working() { return status === "syncing"; },

  /** Pull, then push. Safe to press again; only one run at a time. */
  async syncNow() {
    const user = auth.user;
    if (!user || status === "syncing") return;
    status = "syncing"; message = null; note = null; emit();
    try {
      await run(user.id);
      lastSync = Date.now(); write("last", user.id, lastSync);
      status = "idle";
    } catch (e) { status = "failed"; message = e instanceof Error ? e.message : "Sync failed."; }
    emit();
  },
  loadLast() { const u = auth.user; lastSync = u ? readJson<number>("last", u.id, 0) : 0; emit(); },
  forget(userId: string) { for (const n of ["ledger", "cursor", "last"]) localStorage.removeItem(k(n, userId)); }
};

export function useSync() {
  useSyncExternalStore((l) => { listeners.add(l); return () => { listeners.delete(l); }; }, () => ver);
  return sync;
}

// MARK: One sync run

async function run(userId: string) {
  const ledger: Record<string, LedgerEntry> = readJson("ledger", userId, {});
  let skipped = 0;
  const applied: Record<string, number> = {};
  const removed: string[] = [];
  await normalizeProfile(userId);

  // 1. Pull. Start a few seconds early in case two writes landed out of order.
  const saved = readJson<number>("cursor", userId, 0);
  let next = Math.max(saved - 5_000_000, 0), newest = saved;
  for (;;) {
    const r = await auth.authorized("GET", `v1/sync/pull?cursor=${next}&limit=100`);
    if (r.status !== 200 || !r.body) throw new Error(serverMessage(r));
    for (const c of r.body.changes ?? []) { const inc = incoming(c); if (inc) skipped += await handle(inc, ledger, applied, removed); }
    next = Number(r.body.cursor) || next; newest = Math.max(newest, next);
    if (!r.body.hasMore) break;
  }
  await finish(ledger, applied, removed);
  write("ledger", userId, ledger); write("cursor", userId, newest);

  // 2. Push what changed here.
  const docs = await localDocs();
  const byKey = new Map(docs.map((d) => [docKey(d), d]));
  const todo = plan(docs, ledger, Date.now());
  for (let i = 0; i < todo.length; i += 50) skipped += await push(todo.slice(i, i + 50), byKey, ledger, applied, removed);
  await finish(ledger, applied, removed);
  write("ledger", userId, ledger); write("cursor", userId, newest);
  if (skipped > 0) note = skipped === 1 ? "1 item couldn't be synced." : `${skipped} items couldn't be synced.`;
}

function incoming(o: any): Incoming | null {
  if (!o || typeof o.collection !== "string" || !COLLECTIONS.includes(o.collection) || typeof o.id !== "string" || !Number.isFinite(o.updatedAt)) return null;
  const deleted = o.deleted === true;
  if (!deleted && (!o.data || typeof o.data !== "object")) return null;
  return { collection: o.collection, id: o.id.toLowerCase(), stamp: o.updatedAt, deleted, data: deleted ? null : JSON.stringify(o.data) };
}

async function handle(c: Incoming, ledger: Record<string, LedgerEntry>, applied: Record<string, number>, removed: string[]): Promise<number> {
  const kk = key(c.collection, c.id);
  const entry = ledger[kk];
  const localDoc = await docOf(c.collection as Collection, store.get(c.collection as Collection, c.id));
  const local = localDoc ? { stamp: comparisonStamp(localDoc, entry), hash: localDoc.hash } : null;
  switch (action(c, local, entry)) {
    case "ignore": if (c.deleted && !local) delete ledger[kk]; return 0;
    case "keepLocal": ledger[kk] = { hash: entry?.hash ?? "", stamp: Math.max(entry?.stamp ?? 0, c.stamp) }; return 0;
    case "delete": store.remove(c.collection as Collection, c.id); removed.push(kk); delete applied[kk]; return 0;
    case "apply":
      try { apply(c.collection as Collection, c.id, JSON.parse(c.data!), c.stamp); applied[kk] = c.stamp; return 0; }
      catch { return 1; }
  }
}

/** Stores a remote document. Unknown fields are kept. A copy without a photo never removes the local photo. */
function apply(c: Collection, id: string, data: any, stamp: number) {
  if (!data || typeof data !== "object") throw new Error("bad document");
  const existing = store.get<any>(c, id);
  const doc: Doc = { ...data, id: id.toUpperCase(), updatedAt: isoOf(stamp) };
  if (c === "resume" && !doc.photo && existing?.photo) doc.photo = existing.photo;
  if (c === "resume") {
    if (!Array.isArray(doc.sections) || typeof doc.person !== "object") throw new Error("bad resume");
    doc.sections.forEach((s: any) => { s.uid = s.uid ?? uuid(); (s.items ?? []).forEach((i: any) => { i.uid = i.uid ?? uuid(); i.bullets = i.bullets ?? []; }); });
  }
  store.put(c, doc, false);
}

async function finish(ledger: Record<string, LedgerEntry>, applied: Record<string, number>, removed: string[]) {
  for (const [kk, stamp] of Object.entries(applied)) {
    const i = kk.indexOf("/");
    const d = await docOf(kk.slice(0, i) as Collection, store.get(kk.slice(0, i) as Collection, kk.slice(i + 1)));
    if (d) ledger[kk] = { hash: d.hash, stamp };
  }
  removed.forEach((kk) => delete ledger[kk]);
  for (const kk of Object.keys(applied)) delete applied[kk];
  removed.length = 0;
}

async function push(batch: Outgoing[], byKey: Map<string, LocalDoc>, ledger: Record<string, LedgerEntry>, applied: Record<string, number>, removed: string[]): Promise<number> {
  const body = { changes: batch.map((c) => c.deleted ? { collection: c.collection, id: c.id, updatedAt: c.stamp, deleted: true } : { collection: c.collection, id: c.id, updatedAt: c.stamp, data: JSON.parse(c.data!) }) };
  const r = await auth.authorized("POST", "v1/sync/push", body);
  if (r.status === 400 && batch.length > 1) { let s = 0; for (const c of batch) s += await push([c], byKey, ledger, applied, removed); return s; }
  if (r.status === 400) return 1;
  if (r.status !== 200 || !r.body) throw new Error(serverMessage(r));
  const sent = new Map(batch.map((c) => [key(c.collection, c.id), c]));
  for (const a of r.body.accepted ?? []) {
    const kk = key(a.collection, a.id), c = sent.get(kk);
    if (!c) continue;
    if (c.deleted) delete ledger[kk]; else { const d = byKey.get(kk); if (d) ledger[kk] = { hash: d.hash, stamp: c.stamp }; }
  }
  let skipped = 0;
  for (const cf of r.body.conflicts ?? []) {
    if (cf.error) { skipped++; continue; }
    const inc = incoming(cf);
    if (inc) skipped += await handle(inc, ledger, applied, removed);
  }
  return skipped;
}

// MARK: Local documents

const isBlankProfile = (p: any) => [p.person?.fullName, p.person?.headline, p.person?.email, p.person?.phone, p.person?.location, p.summary].every((x) => !String(x ?? "").trim()) && !(p.person?.links?.length);

async function docOf(c: Collection, doc: Doc | undefined): Promise<LocalDoc | null> {
  if (!doc) return null;
  let data: any = doc, placeholder = false;
  if (c === "resume") {
    // `uid` is only for list keys on this device.
    data = stripUids(doc);
    if (new TextEncoder().encode(canonical(data)).length > MAX_DOC_BYTES) data = { ...data, photo: null };
  }
  if (c === "careerProfile") placeholder = isBlankProfile(doc);
  if (c === "achievement") placeholder = !String(doc.text ?? "").trim();
  const text = canonical(data);
  return { collection: c, id: doc.id.toLowerCase(), stamp: msOf(doc.updatedAt), hash: await sha256(text), data: text, placeholder };
}

function stripUids(resume: any) {
  const r = JSON.parse(JSON.stringify(resume));
  for (const s of r.sections ?? []) { delete s.uid; for (const i of s.items ?? []) delete i.uid; }
  if (r.photo === null) delete r.photo;
  return r;
}

async function localDocs(): Promise<LocalDoc[]> {
  const out: LocalDoc[] = [];
  for (const c of COLLECTIONS) for (const d of store.list(c)) { const x = await docOf(c, d); if (x) out.push(x); }
  return out;
}

/** One career profile per account, and its id is the account id, so every device agrees on it. */
async function normalizeProfile(userId: string) {
  const profiles = store.list("careerProfile");
  if (profiles.length === 0) return;
  const uid = userId.toUpperCase();
  const keeper = profiles.find((p) => p.id === uid) ?? profiles.filter((p) => !isBlankProfile(p)).sort((a, b) => msOf(b.updatedAt) - msOf(a.updatedAt))[0] ?? profiles[0];
  for (const p of profiles) if (p.id !== keeper.id) store.remove("careerProfile", p.id);
  if (keeper.id !== uid) { store.remove("careerProfile", keeper.id); store.put("careerProfile", { ...keeper, id: uid }, false); }
}
