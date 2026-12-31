import { useEffect, useMemo, useState, useSyncExternalStore } from "react";
import { Icon } from "./components/Icon";
import { Toasts, toast } from "./components/ui";
import { Resumes } from "./pages/Resumes";
import { Editor } from "./pages/Editor";
import { Career } from "./pages/Career";
import { Cover } from "./pages/Cover";
import { Applications } from "./pages/Applications";
import { Account, type Appearance } from "./pages/Account";
import { Welcome } from "./pages/Welcome";
import { store, readPref, useDocs, useStorageError, writePref } from "./lib/store";
import { useAuth } from "./lib/auth";
import { sync } from "./lib/sync";
import { newResume } from "./lib/util";

const useHash = () => useSyncExternalStore(
  (l) => { window.addEventListener("hashchange", l); return () => window.removeEventListener("hashchange", l); },
  () => window.location.hash || "#/resumes"
);
const go = (h: string) => { window.location.hash = h; };

const NAV = [
  { id: "resumes", label: "Resumes", icon: "doc" }, { id: "career", label: "Career", icon: "briefcase" },
  { id: "cover", label: "Cover letters", icon: "mail" }, { id: "applications", label: "Applications", icon: "kanban" }
];

export function App() {
  const hash = useHash();
  const [seenWelcome, setSeen] = useState(readPref("welcomed", "") === "1");
  const [, route0, arg] = hash.split("/");
  const a = useAuth();
  const [appearance, setAppearanceState] = useState<Appearance>(readPref("appearance", "system") as Appearance);
  const [systemDark, setSystemDark] = useState(window.matchMedia("(prefers-color-scheme: dark)").matches);
  const [palette, setPalette] = useState(false);
  const dark = appearance === "dark" || (appearance === "system" && systemDark);
  const storageError = useStorageError();
  const nRes = useDocs("resume").length, nApp = useDocs("application").length, nItem = useDocs("careerItem").length;
  const nothingYet = nRes === 0 && nApp === 0 && nItem === 0;
  // First visit with nothing saved and no account: show the welcome page.
  const route = route0 || (!seenWelcome && nothingYet && !a.user && !window.location.hash ? "welcome" : "resumes");
  const counts = { resumes: nRes, cover: useDocs("coverLetter").length, applications: nApp };

  useEffect(() => { document.documentElement.dataset.theme = dark ? "dark" : "light"; }, [dark]);
  useEffect(() => {
    const m = window.matchMedia("(prefers-color-scheme: dark)"); const h = () => setSystemDark(m.matches);
    m.addEventListener("change", h); return () => m.removeEventListener("change", h);
  }, []);
  useEffect(() => {
    const h = (e: KeyboardEvent) => { if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") { e.preventDefault(); setPalette((p) => !p); } };
    window.addEventListener("keydown", h); return () => window.removeEventListener("keydown", h);
  }, []);
  // Quietly sync when signed in: once on load, and again when the tab comes back into view.
  useEffect(() => {
    if (!a.user) return;
    sync.loadLast(); void sync.syncNow();
    const v = () => { if (document.visibilityState === "visible" && Date.now() - sync.lastSync > 120_000) void sync.syncNow(); };
    document.addEventListener("visibilitychange", v); return () => document.removeEventListener("visibilitychange", v);
  }, [a.user?.id]);

  const setAppearance = (x: Appearance) => { setAppearanceState(x); writePref("appearance", x); };
  const active = route;
  const inEditor = (route === "resumes" && !!arg) || (route === "cover" && !!arg);

  const actions = useMemo(() => [
    { label: "New resume", icon: "plus", run: () => { const r = newResume(); store.put("resume", r); go("#/resumes/" + r.id); } },
    ...NAV.map((n) => ({ label: `Go to ${n.label.toLowerCase()}`, icon: n.icon, run: () => go("#/" + n.id) })),
    { label: "Go to account", icon: "user", run: () => go("#/account") },
    { label: "About Resume Builder", icon: "sparkle", run: () => go("#/welcome") },
    { label: dark ? "Switch to light mode" : "Switch to dark mode", icon: dark ? "sun" : "moon", run: () => setAppearance(dark ? "light" : "dark") },
    ...(a.user ? [{ label: "Sync now", icon: "sync", run: () => { void sync.syncNow(); toast("Syncing…"); } }] : [])
  ], [dark, a.user?.id]);

  let page;
  if (route === "resumes" && arg) page = <Editor id={arg} go={go} />;
  else if (route === "career") page = <Career />;
  else if (route === "cover") page = <Cover id={arg} go={go} />;
  else if (route === "applications") page = <Applications />;
  else if (route === "welcome") page = <Welcome go={go} onStart={() => { writePref("welcomed", "1"); setSeen(true); }} />;
  else if (route === "account") page = <Account appearance={appearance} setAppearance={setAppearance} dark={dark} />;
  else page = <Resumes go={go} />;

  return (
    <>
      <div className="shell" style={inEditor ? { gridTemplateColumns: "72px 1fr" } : undefined}>
        <aside className="side" style={inEditor ? { padding: "20px 10px", alignItems: "center" } : undefined}>
          <div className="brand"><div className="logo"><Icon name="doc" size={18} /></div>{!inEditor && "Resume Builder"}</div>
          {!inEditor && <button className="cmdk" onClick={() => setPalette(true)}><Icon name="search" size={16} />Search or jump to<kbd>⌘K</kbd></button>}
          {NAV.map((n) => (
            <button key={n.id} className={"nav" + (active === n.id ? " active" : "")} title={n.label} onClick={() => go("#/" + n.id)}>
              <Icon name={n.icon} />{!inEditor && n.label}{!inEditor && (counts as any)[n.id] > 0 && <span className="count">{(counts as any)[n.id]}</span>}
            </button>
          ))}
          <div className="spacer" />
          {!inEditor && !a.user && <GoogleHint />}
          <button className="me" onClick={() => go("#/account")} title="Account" style={inEditor ? { padding: 6, width: "auto", border: 0 } : undefined}>
            <div className="avatar">{a.user ? (a.user.name || a.user.email).slice(0, 1).toUpperCase() : <Icon name="user" size={17} />}</div>
            {!inEditor && <div style={{ minWidth: 0 }}><b style={{ fontSize: 14 }}>{a.user ? a.user.name || "Account" : "Not signed in"}</b><small>{a.user ? a.user.email : "Sign in to sync"}</small></div>}
          </button>
        </aside>
        <main className="main">
          {storageError && <div className="banner-note" style={{ margin: 16 }}>{storageError}</div>}
          {page}
        </main>
      </div>
      <nav className="tabs-bottom" aria-label="Main">
        {NAV.map((n) => <button key={n.id} className={"nav" + (active === n.id ? " active" : "")} onClick={() => go("#/" + n.id)}><Icon name={n.icon} />{n.label.split(" ")[0]}</button>)}
        <button className={"nav" + (active === "account" ? " active" : "")} onClick={() => go("#/account")}><Icon name="user" />Account</button>
      </nav>
      {palette && <Palette actions={actions} onClose={() => setPalette(false)} />}
      <Toasts />
    </>
  );
}

function GoogleHint() {
  return <button className="btn soft sm" style={{ margin: "0 4px 10px" }} onClick={() => go("#/account")}><Icon name="sync" size={16} />Sign in to sync</button>;
}

function Palette({ actions, onClose }: { actions: { label: string; icon: string; run: () => void }[]; onClose: () => void }) {
  const [q, setQ] = useState(""), [sel, setSel] = useState(0);
  const resumes = useDocs<any>("resume");
  const all = [...actions, ...resumes.map((r) => ({ label: `Open “${r.title}”`, icon: "doc", run: () => go("#/resumes/" + r.id) }))];
  const list = all.filter((x) => x.label.toLowerCase().includes(q.toLowerCase())).slice(0, 12);
  const choose = (i: number) => { const x = list[i]; if (x) { onClose(); x.run(); } };
  return (
    <div className="scrim" style={{ alignItems: "start" }} onMouseDown={(e) => { if (e.target === e.currentTarget) onClose(); }}>
      <div className="palette" role="dialog" aria-label="Command palette">
        <input autoFocus placeholder="Type a command or search…" value={q} onChange={(e) => { setQ(e.target.value); setSel(0); }}
          onKeyDown={(e) => {
            if (e.key === "Escape") onClose();
            else if (e.key === "ArrowDown") { e.preventDefault(); setSel((s) => Math.min(s + 1, list.length - 1)); }
            else if (e.key === "ArrowUp") { e.preventDefault(); setSel((s) => Math.max(s - 1, 0)); }
            else if (e.key === "Enter") choose(sel);
          }} />
        <div className="list">{list.map((x, i) => <button key={x.label} className={i === sel ? "sel" : ""} onMouseEnter={() => setSel(i)} onClick={() => choose(i)}><Icon name={x.icon} size={18} />{x.label}</button>)}
          {list.length === 0 && <div className="muted" style={{ padding: 16 }}>Nothing matches.</div>}</div>
      </div>
    </div>
  );
}
