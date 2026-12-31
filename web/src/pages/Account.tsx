import { useEffect, useRef, useState } from "react";
import { Confirm, PageHead, Seg, toast } from "../components/ui";
import { Icon } from "../components/Icon";
import { auth, mountGoogleButton, useAuth } from "../lib/auth";
import { googleConfigured, serverConfigured } from "../lib/api";
import { sync, useSync } from "../lib/sync";
import { store } from "../lib/store";
import { COLLECTIONS } from "../lib/types";
import { downloadText, relativeTime } from "../lib/util";
import { sampleResume } from "../lib/sample";

export type Appearance = "system" | "light" | "dark";

export function GoogleButton({ dark }: { dark: boolean }) {
  const ref = useRef<HTMLDivElement>(null);
  const [err, setErr] = useState<string | null>(null);
  useEffect(() => { if (ref.current) mountGoogleButton(ref.current, dark).catch((e) => setErr(e.message)); }, [dark]);
  return <><div ref={ref} style={{ minHeight: 44 }} />{err && <p className="small" style={{ color: "var(--danger)" }}>{err}</p>}</>;
}

export function Account({ appearance, setAppearance, dark }: { appearance: Appearance; setAppearance: (a: Appearance) => void; dark: boolean }) {
  const a = useAuth(); const s = useSync();
  const [deleting, setDeleting] = useState(false), [wiping, setWiping] = useState(false);
  useEffect(() => { void auth.refreshProfile(); sync.loadLast(); }, [a.user?.id]);
  const u = a.user;
  const counts = { Resumes: store.count("resume"), "Cover letters": store.count("coverLetter"), Applications: store.count("application"), "Career items": store.count("careerItem") + store.count("achievement") + store.count("careerSkill") };

  return (
    <div className="page" style={{ maxWidth: 760 }}>
      <PageHead title="Account" sub="Sign in to sync with your phone and get more free AI." />
      <div className="stack" style={{ gap: 22 }}>
        {!u ? (
          <div className="card pad stack" style={{ alignItems: "flex-start" }}>
            <h3>Not signed in</h3>
            <p className="muted">Everything works without an account, saved in this browser only. Sign in to back it up, sync it with the iPhone and Android apps, and use free AI each day.</p>
            {googleConfigured ? <GoogleButton dark={dark} /> : <div className="banner-note" style={{ margin: 0 }}>{serverConfigured ? "Add VITE_GOOGLE_CLIENT_ID to web/.env.local to turn on Google sign-in." : "Add VITE_API_URL and VITE_GOOGLE_CLIENT_ID to web/.env.local to turn on sign-in and sync. See web/README.md."}</div>}
            {a.busy && <span className="muted small">Signing in…</span>}
            {a.error && <span className="small" style={{ color: "var(--danger)" }}>{a.error}</span>}
          </div>
        ) : (
          <>
            <div className="card pad" style={{ display: "flex", gap: 16, alignItems: "center" }}>
              <div className="avatar" style={{ width: 60, height: 60, fontSize: 20 }}>{initials(u.name || u.email)}</div>
              <div style={{ flex: 1 }}><b style={{ fontSize: 17 }}>{u.name || u.email}</b>{u.name && <div className="muted small">{u.email}</div>}
                <div className="small" style={{ color: "var(--ok)", marginTop: 4, display: "flex", gap: 6, alignItems: "center" }}><Icon name="check" size={15} />Signed in with Google</div></div>
              <button className="btn ghost" onClick={() => auth.signOut()}><Icon name="logout" size={17} />Sign out</button>
            </div>
            <div className="card pad stack">
              <h3>Sync</h3>
              <div className="muted small">{s.lastSync ? `Last synced ${relativeTime(s.lastSync)}.` : "Not synced yet. Tap Sync now to back up and bring in anything from your other devices."}</div>
              {s.status === "failed" && <div className="small" style={{ color: "var(--danger)" }}>{s.message}</div>}
              {s.note && <div className="small muted">{s.note}</div>}
              <div><button className="btn" disabled={s.working} onClick={() => sync.syncNow().then(() => { if (sync.status === "idle") toast("Synced."); })}><Icon name="sync" size={17} />{s.working ? "Syncing…" : "Sync now"}</button></div>
            </div>
            {a.usage && <div className="card pad stack"><h3>AI usage</h3>
              <div style={{ display: "flex", justifyContent: "space-between" }}><span>Free AI today</span><span className="muted">{a.usage.used} of {a.usage.limit}</span></div>
              <div className="bar"><i style={{ width: `${a.usage.limit ? Math.min(100, (a.usage.used / a.usage.limit) * 100) : 0}%` }} /></div>
              <div className="muted small">Resets at midnight UTC. {a.usage.lifetime} {a.usage.lifetime === 1 ? "use" : "uses"} all time.</div></div>}
          </>
        )}

        <div className="card pad stack">
          <h3>Appearance</h3>
          <Seg value={appearance} onChange={setAppearance} options={[{ id: "system", label: "System" }, { id: "light", label: "Light" }, { id: "dark", label: "Dark" }]} />
        </div>

        <div className="card pad stack">
          <h3>On this browser</h3>
          {Object.entries(counts).map(([k, v]) => <div className="kv" key={k}><span>{k}</span><span className="muted">{v}</span></div>)}
          <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
            <button className="btn ghost" onClick={() => downloadText("Resume Builder data.json", JSON.stringify(Object.fromEntries(COLLECTIONS.map((c) => [c, store.list(c)])), null, 2))}><Icon name="download" size={17} />Export everything</button>
            <button className="btn ghost" onClick={() => { const r = sampleResume(); store.put("resume", r); toast("Added a sample resume."); }}>Add a sample resume</button>
            <button className="btn danger" onClick={() => setWiping(true)}>Delete data on this browser</button>
          </div>
          <p className="muted small">Your documents are stored in this browser's local storage, and in your account's private space if you sync. They're not encrypted in the browser, so don't use a shared computer.</p>
        </div>

        {u && <div className="card pad stack"><h3>Delete account</h3><p className="muted small">Removes your account and everything we store for it on our server. Data in this browser stays.</p>
          <div><button className="btn danger" onClick={() => setDeleting(true)}>Delete account…</button></div>{a.error && <span className="small" style={{ color: "var(--danger)" }}>{a.error}</span>}</div>}
      </div>
      {deleting && <Confirm title="Delete your account?" text="This permanently removes your account and everything we store for it. Data on your devices isn't deleted. This can't be undone." action="Delete account" onClose={() => setDeleting(false)} onYes={async () => { const id = auth.user?.id; if (await auth.deleteAccount() && id) { sync.forget(id); toast("Account deleted."); } }} />}
      {wiping && <Confirm title="Delete data on this browser?" text="Removes all resumes, letters, applications and career data stored here. Synced copies on the server stay, and come back if you sync again." action="Delete" onClose={() => setWiping(false)} onYes={() => { store.clearAll(); if (auth.user) sync.forget(auth.user.id); toast("Local data deleted."); }} />}
    </div>
  );
}
const initials = (n: string) => n.split(/[\s@.]+/).filter(Boolean).slice(0, 2).map((x) => x[0]?.toUpperCase()).join("") || "?";
