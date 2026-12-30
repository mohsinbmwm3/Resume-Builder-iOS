import { isValidDeviceId } from "./core.mjs";

export const COLLECTIONS = new Set([
  "resume", "coverLetter", "application", "careerProfile", "careerItem", "achievement", "careerSkill", "settings"
]);
export const MAX_CHANGES_PER_PUSH = 50;
export const MAX_DOC_BYTES = 300_000;      // DynamoDB items are limited to 400 KB
export const MAX_DOCS_PER_USER = 5000;
export const TOMBSTONE_TTL = 120 * 86400;  // seconds a deletion is remembered
const FUTURE_SLACK_MS = 5 * 60 * 1000;

let counter = 0;
/** Ordering number for pulls: milliseconds since 1970 times 1000, plus a small suffix to break ties. */
export function nextRev(nowMs) {
  counter = (counter + 1) % 1000;
  return nowMs * 1000 + counter;
}

const docKey = (collection, id) => `DOC#${collection}#${id}`;

/** Checks a push body. Returns { ok, changes } or { ok:false, error }. */
export function validatePush(body, nowMs) {
  if (!body || !Array.isArray(body.changes)) return { ok: false, error: "changes must be an array." };
  if (body.changes.length === 0) return { ok: true, changes: [] };
  if (body.changes.length > MAX_CHANGES_PER_PUSH) return { ok: false, error: `Send at most ${MAX_CHANGES_PER_PUSH} changes at a time.` };
  const seen = new Set();
  const changes = [];
  for (const c of body.changes) {
    if (!c || typeof c !== "object") return { ok: false, error: "Each change must be an object." };
    if (!COLLECTIONS.has(c.collection)) return { ok: false, error: `Unknown collection: ${String(c.collection).slice(0, 30)}.` };
    if (!isValidDeviceId(c.id)) return { ok: false, error: "Each id must be a UUID." };
    if (!Number.isFinite(c.updatedAt) || c.updatedAt <= 0) return { ok: false, error: "updatedAt must be milliseconds since 1970." };
    const key = `${c.collection}/${c.id}`.toLowerCase();
    if (seen.has(key)) return { ok: false, error: "The same document appears twice in one push." };
    seen.add(key);
    const deleted = c.deleted === true;
    let data = null;
    if (!deleted) {
      if (!c.data || typeof c.data !== "object" || Array.isArray(c.data)) return { ok: false, error: "data must be an object." };
      data = JSON.stringify(c.data);
      if (Buffer.byteLength(data) > MAX_DOC_BYTES) return { ok: false, error: "A document is too large to sync." };
    }
    changes.push({
      collection: c.collection, id: c.id.toLowerCase(), deleted, data,
      // A device with a wrong clock can't claim to be far in the future and win every conflict.
      updatedAt: Math.min(Math.floor(c.updatedAt), nowMs + FUTURE_SLACK_MS)
    });
  }
  return { ok: true, changes };
}

const toWire = (item) => ({
  collection: item.collection, id: item.id, updatedAt: item.updatedAt,
  deleted: item.deleted === true, data: item.deleted ? null : JSON.parse(item.data), rev: item.rev
});

/**
 * Applies a push. Last write wins per document, judged by the device's updatedAt.
 * Returns { accepted, conflicts, cursor } where conflicts holds the newer server copies.
 */
export async function applyPush({ db, userId, changes, nowMs }) {
  const accepted = [];
  const conflicts = [];
  for (const c of changes) {
    const pk = `USER#${userId}`;
    const sk = docKey(c.collection, c.id);
    const existing = await db.get(pk, sk);

    if (!existing && !c.deleted) {
      const ok = await db.addCapped(pk, "PROFILE", "docCount", 1, MAX_DOCS_PER_USER);
      if (!ok) { conflicts.push({ collection: c.collection, id: c.id, error: "limit" }); continue; }
    }
    const item = {
      pk, sk, gsi1pk: pk, gsi1sk: nextRev(nowMs),
      collection: c.collection, id: c.id, updatedAt: c.updatedAt,
      deleted: c.deleted, data: c.data, rev: 0,
      ...(c.deleted ? { expiresAt: Math.floor(nowMs / 1000) + TOMBSTONE_TTL } : {})
    };
    item.rev = item.gsi1sk;
    const wrote = await db.putDocIfNotOlder(item);
    if (wrote) accepted.push({ collection: c.collection, id: c.id, rev: item.rev });
    else {
      const current = await db.get(pk, sk);
      conflicts.push(current ? toWire(current) : { collection: c.collection, id: c.id, error: "conflict" });
    }
  }
  const cursor = accepted.reduce((m, a) => Math.max(m, a.rev), 0);
  return { accepted, conflicts, cursor };
}

/** Everything changed after `cursor`, oldest first. */
export async function pull({ db, userId, cursor, limit }) {
  const size = Math.min(Math.max(Number(limit) || 100, 1), 200);
  const after = Math.max(Number(cursor) || 0, 0);
  const items = await db.queryRev(`USER#${userId}`, after, size + 1);
  const page = items.slice(0, size);
  return {
    changes: page.map(toWire),
    cursor: page.length ? page[page.length - 1].gsi1sk : after,
    hasMore: items.length > size
  };
}
