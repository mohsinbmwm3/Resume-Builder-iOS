// The decisions behind sync. A direct port of the Android and iPhone logic so every platform agrees.
export interface LedgerEntry { hash: string; stamp: number }
export interface LocalDoc { collection: string; id: string; stamp: number; hash: string; data: string; placeholder: boolean }
export interface Outgoing { collection: string; id: string; stamp: number; deleted: boolean; data: string | null }
export interface Incoming { collection: string; id: string; stamp: number; deleted: boolean; data: string | null }
export type Action = "apply" | "delete" | "ignore" | "keepLocal";

export const key = (collection: string, id: string) => `${collection}/${id.toLowerCase()}`;
export const docKey = (d: { collection: string; id: string }) => key(d.collection, d.id);
export const comparisonStamp = (d: LocalDoc, entry: LedgerEntry | undefined) => (d.placeholder && !entry ? 0 : d.stamp);

/** Same content always gives the same text: keys sorted at every level. */
export function canonical(value: unknown): string {
  const sort = (v: any): any => Array.isArray(v) ? v.map(sort)
    : v && typeof v === "object" ? Object.fromEntries(Object.keys(v).sort().filter((k) => v[k] !== undefined).map((k) => [k, sort(v[k])])) : v;
  return JSON.stringify(sort(value));
}

export async function sha256(text: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return Array.from(new Uint8Array(buf), (b) => b.toString(16).padStart(2, "0")).join("");
}

export function plan(local: LocalDoc[], ledger: Record<string, LedgerEntry>, now: number): Outgoing[] {
  const out: Outgoing[] = [];
  const present = new Set<string>();
  for (const doc of local) {
    const k = docKey(doc);
    present.add(k);
    const entry = ledger[k];
    if (doc.placeholder && !entry) continue;
    if (entry && entry.hash === doc.hash) continue;
    let stamp = doc.stamp;
    if (entry) stamp = doc.stamp > entry.stamp ? doc.stamp : Math.max(now, entry.stamp + 1);
    out.push({ collection: doc.collection, id: doc.id, stamp, deleted: false, data: doc.data });
  }
  for (const [k, entry] of Object.entries(ledger)) {
    if (present.has(k)) continue;
    const i = k.indexOf("/");
    if (i < 0) continue;
    out.push({ collection: k.slice(0, i), id: k.slice(i + 1), stamp: Math.max(now, entry.stamp + 1), deleted: true, data: null });
  }
  return out.sort((a, b) => (a.collection + a.id < b.collection + b.id ? -1 : 1));
}

export function action(remote: Incoming, local: { stamp: number; hash: string } | null, entry: LedgerEntry | undefined): Action {
  if (remote.deleted) {
    if (!local) return "ignore";
    const unsent = entry ? entry.hash !== local.hash : true;
    return unsent ? "keepLocal" : "delete";
  }
  if (!local) return entry ? "ignore" : "apply";
  if (entry && entry.stamp >= remote.stamp && entry.hash === local.hash) return "ignore";
  return remote.stamp > local.stamp ? "apply" : "ignore";
}
