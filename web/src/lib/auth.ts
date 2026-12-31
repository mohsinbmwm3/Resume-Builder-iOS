import { useSyncExternalStore } from "react";
import { ApiError, GOOGLE_CLIENT_ID, googleConfigured, send, serverMessage, type Reply } from "./api";

export interface User { id: string; email: string; name: string }
export interface Usage { used: number; limit: number; lifetime: number }
interface Session { access: string; refresh: string; expiry: number; user: User }

const KEY = "rb.session.v1";
let session: Session | null = readSession();
let usage: Usage | null = null;
let busy = false;
let error: string | null = null;
let ver = 0;
const listeners = new Set<() => void>();
const emit = () => { ver++; listeners.forEach((l) => l()); };

function readSession(): Session | null {
  try { const s = JSON.parse(localStorage.getItem(KEY) ?? "null"); return s?.access && s?.refresh && s?.user?.id ? s : null; } catch { return null; }
}
function writeSession(s: Session | null) {
  session = s;
  try { s ? localStorage.setItem(KEY, JSON.stringify(s)) : localStorage.removeItem(KEY); } catch { /* ignore */ }
  emit();
}

export const auth = {
  get user() { return session?.user ?? null; },
  get usage() { return usage; },
  get busy() { return busy; },
  get error() { return error; },
  get signedIn() { return session !== null; },

  async signInWithGoogleToken(idToken: string, nonce: string) {
    busy = true; error = null; emit();
    try {
      const r = await send("POST", "v1/auth/google", { idToken, nonce });
      const s = parse(r);
      if (!s) throw new ApiError(serverMessage(r), r.status);
      writeSession(s);
      void auth.refreshProfile();
    } catch (e) { error = e instanceof Error ? e.message : "Sign-in didn't finish."; }
    finally { busy = false; emit(); }
  },

  async signOut() {
    const s = session;
    if (s) { try { await send("POST", "v1/auth/logout", { refreshToken: s.refresh }); } catch { /* signing out locally anyway */ } }
    usage = null; writeSession(null);
  },

  async deleteAccount(): Promise<boolean> {
    busy = true; error = null; emit();
    try {
      const r = await auth.authorized("DELETE", "v1/account");
      if (r.status !== 200) throw new ApiError(serverMessage(r), r.status);
      usage = null; writeSession(null);
      return true;
    } catch (e) { error = e instanceof Error ? e.message : "Couldn't delete the account."; return false; }
    finally { busy = false; emit(); }
  },

  async refreshProfile() {
    if (!session) return;
    try {
      const r = await auth.authorized("GET", "v1/me");
      const u = r.status === 200 ? r.body?.usage : null;
      if (u) { usage = { used: Number(u.used) || 0, limit: Number(u.limit) || 0, lifetime: Number(u.lifetime) || 0 }; emit(); }
    } catch { /* usage is optional */ }
  },

  /** A call with the account token. If the token is stale, refreshes once and retries. */
  async authorized(method: string, path: string, body?: unknown): Promise<Reply> {
    if (!session) throw new ApiError("Sign in first.", 401);
    await ensureFresh();
    let r = await send(method, path, body, session?.access);
    if (r.status === 401 && session) {
      if (await refresh()) r = await send(method, path, body, session?.access);
    }
    if (r.status === 401) { writeSession(null); throw new ApiError("Your session ended. Sign in again.", 401); }
    return r;
  }
};

function parse(r: Reply): Session | null {
  const b = r.body;
  if (r.status !== 200 || !b?.accessToken || !b?.refreshToken || !b?.user?.id) return null;
  return {
    access: b.accessToken, refresh: b.refreshToken, expiry: Date.now() + (Number(b.expiresIn) || 3600) * 1000,
    user: { id: String(b.user.id), email: String(b.user.email ?? ""), name: String(b.user.name ?? "") }
  };
}

let refreshing: Promise<boolean> | null = null;
function refresh(): Promise<boolean> {
  if (refreshing) return refreshing;
  const s = session;
  if (!s) return Promise.resolve(false);
  refreshing = (async () => {
    try {
      const r = await send("POST", "v1/auth/refresh", { refreshToken: s.refresh });
      const next = parse(r);
      if (next) { writeSession(next); return true; }
      if (r.status === 401 || r.status === 400) writeSession(null);
      return false;
    } catch { return false; }
    finally { refreshing = null; }
  })();
  return refreshing;
}
async function ensureFresh() { if (session && session.expiry - Date.now() < 60_000) await refresh(); }

export function useAuth() {
  useSyncExternalStore((l) => { listeners.add(l); return () => { listeners.delete(l); }; }, () => ver);
  return auth;
}

// MARK: Google Identity Services
let gsiLoading: Promise<void> | null = null;
function loadGsi(): Promise<void> {
  if ((window as any).google?.accounts?.id) return Promise.resolve();
  if (gsiLoading) return gsiLoading;
  gsiLoading = new Promise((resolve, reject) => {
    const s = document.createElement("script");
    s.src = "https://accounts.google.com/gsi/client"; s.async = true;
    s.onload = () => resolve();
    s.onerror = () => { gsiLoading = null; reject(new Error("Couldn't load Google sign-in.")); };
    document.head.appendChild(s);
  });
  return gsiLoading;
}

/** Draws the official Google button into `el`. Returns a cleanup function. */
export async function mountGoogleButton(el: HTMLElement, dark: boolean): Promise<void> {
  if (!googleConfigured) return;
  await loadGsi();
  const nonce = Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, "0")).join("");
  const g = (window as any).google.accounts.id;
  g.initialize({
    client_id: GOOGLE_CLIENT_ID, nonce, ux_mode: "popup", use_fedcm_for_prompt: true,
    callback: (resp: { credential?: string }) => { if (resp.credential) void auth.signInWithGoogleToken(resp.credential, nonce); }
  });
  el.innerHTML = "";
  g.renderButton(el, { type: "standard", theme: dark ? "filled_black" : "outline", size: "large", shape: "pill", text: "continue_with", width: 280 });
}
