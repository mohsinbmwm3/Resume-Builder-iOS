import { useMemo } from "react";
import { Icon } from "../components/Icon";
import { Scaled } from "../components/ResumeSheet";
import { sampleResume } from "../lib/sample";
import { store } from "../lib/store";
import { newResume } from "../lib/util";
import { TEMPLATES } from "../lib/types";

const FEATURES = [
  { icon: "doc", title: "Live preview", text: "See the page change as you type. Drag sections, jobs and bullets into the order you want." },
  { icon: "target", title: "Job match", text: "Paste a job post and see which key words your resume already says, and which it's missing." },
  { icon: "briefcase", title: "One career profile", text: "Write your history once, then build a tailored resume for any role from it." },
  { icon: "kanban", title: "Application board", text: "Track every job from wishlist to offer. Drag cards as things move along." },
  { icon: "sparkle", title: "AI that stays honest", text: "Improve a bullet or draft a cover letter. It only uses facts you wrote." },
  { icon: "sync", title: "Phone and web in sync", text: "Sign in to keep your iPhone, Android and browser up to date, for free." }
];

export function Welcome({ go, onStart }: { go: (h: string) => void; onStart: () => void }) {
  const sample = useMemo(() => sampleResume(), []);
  const start = () => { onStart(); const r = newResume(); store.put("resume", r); go("#/resumes/" + r.id); };
  return (
    <div className="page" style={{ maxWidth: 1080 }}>
      <section className="hero" style={{ maxWidth: 760 }}>
        <span className="chip" style={{ background: "var(--accent-soft)", color: "var(--accent)", marginBottom: 18 }}><Icon name="sparkle" size={14} />Free. No account needed to start.</span>
        <h1>A resume that gets you the interview, built in minutes.</h1>
        <p>Clean templates, a live preview, and a job match check. Everything stays in your browser until you choose to sync it.</p>
        <div style={{ display: "flex", gap: 12, justifyContent: "center", flexWrap: "wrap" }}>
          <button className="btn" style={{ padding: "13px 22px", fontSize: 15 }} onClick={start}>Start a resume</button>
          <button className="btn ghost" style={{ padding: "13px 22px", fontSize: 15 }} onClick={() => { onStart(); go("#/account"); }}>Sign in to sync</button>
        </div>
      </section>

      <section style={{ display: "flex", gap: 22, justifyContent: "center", margin: "10px 0 56px", flexWrap: "wrap", perspective: 1200 }}>
        {TEMPLATES.slice(0, 4).map((t, i) => (
          <div key={t.id} style={{ width: 230, transform: `translateY(${i % 2 ? 26 : 0}px) rotate(${(i - 1.5) * 1.6}deg)`, borderRadius: 10, overflow: "hidden", boxShadow: "var(--shadow)", border: "1px solid var(--line)", background: "#fff" }}>
            <Scaled r={{ ...sample, theme: { ...sample.theme, template: t.id, accentHex: ["#4F46E5", "#7C3AED", "#0EA5E9", "#111827"][i] } }} />
          </div>
        ))}
      </section>

      <section style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(300px, 1fr))", gap: 18, marginTop: 40 }}>
        {FEATURES.map((f) => (
          <div key={f.title} className="card pad stack" style={{ gap: 8 }}>
            <div className="avatar" style={{ borderRadius: 12, width: 40, height: 40 }}><Icon name={f.icon} size={20} /></div>
            <h3 style={{ fontSize: 16 }}>{f.title}</h3><p className="muted" style={{ fontSize: 14.5 }}>{f.text}</p>
          </div>
        ))}
      </section>

      <section className="card pad" style={{ marginTop: 48, textAlign: "center", padding: 36 }}>
        <h2 style={{ fontSize: 26, letterSpacing: "-.02em" }}>Your data is yours</h2>
        <p className="muted" style={{ maxWidth: 560, margin: "10px auto 20px" }}>Documents live in this browser. If you sign in, they sync to a private space only you can open, and you can export or delete everything at any time.</p>
        <button className="btn" onClick={start}>Make my first resume</button>
      </section>
    </div>
  );
}
