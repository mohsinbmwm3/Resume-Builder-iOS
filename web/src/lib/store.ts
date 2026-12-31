import { useSyncExternalStore } from "react";
import { COLLECTIONS, type Collection, type Doc } from "./types";
import { isoNow } from "./util";

type State = Record<Collection, Record<string, Doc>>;
const KEY = "rb.docs.v1";
const empty = (): State => Object.fromEntries(COLLECTIONS.map((c) => [c, {}])) as State;

function load(): State {
  try {
    const raw = localStorage.getItem(KEY);
    if (!raw) return empty();
    const parsed = JSON.parse(raw);
    const s = empty();
    for (const c of COLLECTIONS) if (parsed?.[c] && typeof parsed[c] === "object") s[c] = parsed[c];
    return s;
  } catch { return empty(); }
}

let state: State = load();
let version = 0;
const listeners = new Set<() => void>();
const cache = new Map<string, { v: number; list: Doc[] }>();
let saveTimer: number | undefined;
export let storageError: string | null = null;

function persist() {
  window.clearTimeout(saveTimer);
  saveTimer = window.setTimeout(() => {
    try { localStorage.setItem(KEY, JSON.stringify(state)); storageError = null; }
    catch { storageError = "This browser has no room left to save. Export a backup and delete something."; emit(); }
  }, 250);
}
function emit() { version++; listeners.forEach((l) => l()); }
const subscribe = (l: () => void) => { listeners.add(l); return () => { listeners.delete(l); }; };

export const store = {
  list<T extends Doc = Doc>(c: Collection): T[] {
    const hit = cache.get(c);
    if (hit && hit.v === version) return hit.list as T[];
    const list = Object.values(state[c]).sort((a, b) => (a.updatedAt < b.updatedAt ? 1 : a.updatedAt > b.updatedAt ? -1 : 0));
    cache.set(c, { v: version, list });
    return list as T[];
  },
  get<T extends Doc = Doc>(c: Collection, id: string): T | undefined { return state[c][id.toLowerCase()] as T | undefined; },
  /** Saves a document. By default stamps it as edited now. Sync passes touch=false to keep the remote time. */
  put<T extends Doc>(c: Collection, doc: T, touch = true): T {
    const next = { ...doc, id: doc.id.toUpperCase(), updatedAt: touch ? isoNow() : doc.updatedAt } as T;
    state = { ...state, [c]: { ...state[c], [next.id.toLowerCase()]: next } };
    persist(); emit();
    return next;
  },
  remove(c: Collection, id: string) {
    const { [id.toLowerCase()]: _gone, ...rest } = state[c];
    state = { ...state, [c]: rest };
    persist(); emit();
  },
  clearAll() { state = empty(); persist(); emit(); },
  count(c: Collection) { return Object.keys(state[c]).length; },
  subscribe
};

export function useDocs<T extends Doc = Doc>(c: Collection): T[] {
  return useSyncExternalStore(subscribe, () => store.list<T>(c)) as T[];
}
export function useDoc<T extends Doc = Doc>(c: Collection, id: string | undefined): T | undefined {
  useSyncExternalStore(subscribe, () => version);
  return id ? store.get<T>(c, id) : undefined;
}
export function useStorageError(): string | null {
  useSyncExternalStore(subscribe, () => version);
  return storageError;
}

// MARK: Small settings kept beside the documents (never anything private)
export function readPref(key: string, fallback: string): string { try { return localStorage.getItem("rb.pref." + key) ?? fallback; } catch { return fallback; } }
export function writePref(key: string, value: string) { try { localStorage.setItem("rb.pref." + key, value); } catch { /* ignore */ } }
