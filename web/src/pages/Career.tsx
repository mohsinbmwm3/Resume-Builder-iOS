import { useEffect, useState } from "react";
import { Confirm, Empty, Field, Modal, PageHead, Seg, toast } from "../components/ui";
import { Icon } from "../components/Icon";
import { store, useDocs } from "../lib/store";
import { auth } from "../lib/auth";
import { clone, dateRange, isoNow, uuid } from "../lib/util";

const KINDS = [
  { raw: "job", title: "Work experience", singular: "job", org: "Employer", ttl: "Job title" },
  { raw: "education", title: "Education", singular: "school", org: "School", ttl: "Degree or program" },
  { raw: "certification", title: "Certifications", singular: "certification", org: "Issued by", ttl: "Name" },
  { raw: "project", title: "Projects", singular: "project", org: "For (company or context)", ttl: "Project name" }
];
const monthValue = (iso?: string | null) => (iso ? iso.slice(0, 7) : "");
const fromMonth = (v: string): string | null => (/^\d{4}-\d{2}$/.test(v) ? `${v}-01T00:00:00Z` : null);

export function Career() {
  const profiles = useDocs<any>("careerProfile");
  const items = useDocs<any>("careerItem");
  const achievements = useDocs<any>("achievement");
  const skills = useDocs<any>("careerSkill");
  const [view, setView] = useState<"history" | "achievements" | "skills">("history");
  const [editing, setEditing] = useState<string | null>(null);
  const [clearing, setClearing] = useState(false);
  const profile = profiles[0];

  // There is one profile. Once signed in its id is the account id, so every device agrees on it.
  useEffect(() => {
    if (profiles.length === 0) store.put("careerProfile", { id: auth.user?.id.toUpperCase() ?? uuid(), person: { fullName: "", headline: "", email: "", phone: "", location: "", links: [] }, summary: "", createdAt: isoNow(), updatedAt: isoNow() }, false);
  }, [profiles.length]);

  const p = profile ?? { person: { fullName: "", headline: "", email: "", phone: "", location: "" }, summary: "" };
  const has = (s: string) => !!String(s ?? "").trim();
  const steps: [string, boolean][] = [
    ["add your name and headline", has(p.person.fullName) && has(p.person.headline)], ["add an email or phone number", has(p.person.email) || has(p.person.phone)],
    ["write a short summary", has(p.summary)], ["add a job", items.some((i) => i.kindRaw === "job")], ["add your education", items.some((i) => i.kindRaw === "education")],
    ["add at least 5 achievements", achievements.length >= 5], ["add at least 5 skills", skills.length >= 5]
  ];
  const done = steps.filter((s) => s[1]).length, next = steps.find((s) => !s[1]);
  const empty = items.length === 0 && achievements.length === 0 && skills.length === 0;
  const setProfile = (fn: (d: any) => void) => { const d = clone(profile); fn(d); store.put("careerProfile", d); };

  return (
    <div className="page">
      <PageHead title="Career" sub="Keep your whole work history here once. Build a resume for any job from it.">
        {!empty && <button className="btn ghost" onClick={() => setClearing(true)}>Clear profile</button>}
      </PageHead>
      {profile && (
        <div className="split">
          <div className="stack">
            <div className="card pad stack">
              <div style={{ display: "flex", justifyContent: "space-between" }}><h3>Profile strength</h3><span className="muted small">{done} of {steps.length}</span></div>
              <div className="bar"><i style={{ width: `${(done / steps.length) * 100}%` }} /></div>
              <p className="muted small">{next ? `Next: ${next[0]}` : "Your profile is ready to build resumes from."}</p>
            </div>
            <div className="card pad stack">
              <h3>About you</h3>
              <Field label="Full name" value={p.person.fullName} onChange={(v) => setProfile((d) => { d.person.fullName = v; })} />
              <Field label="Headline" value={p.person.headline} onChange={(v) => setProfile((d) => { d.person.headline = v; })} />
              <Field label="Email" type="email" value={p.person.email} onChange={(v) => setProfile((d) => { d.person.email = v; })} />
              <Field label="Phone" type="tel" value={p.person.phone} onChange={(v) => setProfile((d) => { d.person.phone = v; })} />
              <Field label="Location" value={p.person.location} onChange={(v) => setProfile((d) => { d.person.location = v; })} />
              <Field label="Summary" multiline rows={5} value={p.summary} onChange={(v) => setProfile((d) => { d.summary = v; })} />
            </div>
          </div>
          <div className="stack">
            <Seg value={view} onChange={setView} options={[{ id: "history", label: "History" }, { id: "achievements", label: `Achievements · ${achievements.length}` }, { id: "skills", label: `Skills · ${skills.length}` }]} />
            {view === "history" && KINDS.map((k) => {
              const list = items.filter((i) => i.kindRaw === k.raw).sort((a, b) => (b.startDate ?? "").localeCompare(a.startDate ?? ""));
              return (
                <div key={k.raw} className="stack" style={{ gap: 8 }}>
                  <div className="muted small" style={{ fontWeight: 650, paddingLeft: 6 }}>{k.title}</div>
                  <div className="list-rows">
                    {list.map((i) => {
                      const n = achievements.filter((a) => (a.itemID ?? "").toUpperCase() === i.id).length;
                      return <button key={i.id} className="lrow" onClick={() => setEditing(i.id)}><span style={{ flex: 1 }}>
                        <b>{[i.title, i.organization].filter(Boolean).join(", ") || `Untitled ${k.singular}`}</b>
                        <small>{dateRange(i) || "No dates"}{n ? ` · ${n} achievement${n === 1 ? "" : "s"}` : ""}</small></span><span className="muted"><Icon name="back" size={16} /></span></button>;
                    })}
                    <button className="lrow" style={{ color: "var(--accent)", fontWeight: 620 }} onClick={() => { const it = { id: uuid(), kindRaw: k.raw, organization: "", title: "", location: "", startDate: null, endDate: null, createdAt: isoNow(), updatedAt: isoNow() }; store.put("careerItem", it); setEditing(it.id); }}><Icon name="plus" size={18} />Add {k.singular}</button>
                  </div>
                </div>
              );
            })}
            {view === "achievements" && <Achievements achievements={achievements} items={items} />}
            {view === "skills" && <Skills skills={skills} />}
          </div>
        </div>
      )}
      {editing && store.get("careerItem", editing) && <ItemEditor id={editing} onClose={() => setEditing(null)} achievements={achievements} />}
      {clearing && <Confirm title="Clear your career profile?" text="This deletes saved jobs, education, skills and achievements. Your resumes, cover letters and applications aren't touched." action="Clear everything"
        onClose={() => setClearing(false)} onYes={() => { items.forEach((i) => store.remove("careerItem", i.id)); achievements.forEach((a) => store.remove("achievement", a.id)); skills.forEach((s) => store.remove("careerSkill", s.id)); toast("Career profile cleared."); }} />}
    </div>
  );
}

function ItemEditor({ id, onClose, achievements }: { id: string; onClose: () => void; achievements: any[] }) {
  const item = useDocs<any>("careerItem").find((i) => i.id === id.toUpperCase());
  const [confirm, setConfirm] = useState(false);
  if (!item) return null;
  const kind = KINDS.find((k) => k.raw === item.kindRaw) ?? KINDS[0];
  const set = (fn: (d: any) => void) => { const d = clone(item); fn(d); store.put("careerItem", d); };
  const mine = achievements.filter((a) => (a.itemID ?? "").toUpperCase() === item.id);
  return (
    <Modal onClose={onClose} wide>
      <h2>{kind.singular[0].toUpperCase() + kind.singular.slice(1)}</h2><div style={{ height: 14 }} />
      <div className="stack">
        <div className="row"><Field label={kind.org} value={item.organization} onChange={(v) => set((d) => { d.organization = v; })} /><Field label={kind.ttl} value={item.title} onChange={(v) => set((d) => { d.title = v; })} /></div>
        <div className="row"><Field label="Start" type="month" value={monthValue(item.startDate)} onChange={(v) => set((d) => { d.startDate = fromMonth(v); })} /><Field label="End (blank = present)" type="month" value={monthValue(item.endDate)} onChange={(v) => set((d) => { d.endDate = fromMonth(v); })} /><Field label="Location" value={item.location} onChange={(v) => set((d) => { d.location = v; })} /></div>
        <h3 style={{ marginTop: 8 }}>Achievements here</h3>
        {mine.map((a) => <div className="bullet" key={a.id}><textarea className="textarea" rows={1} value={a.text} onChange={(e) => store.put("achievement", { ...a, text: e.target.value })} /><button className="iconbtn" aria-label="Remove" onClick={() => store.remove("achievement", a.id)}><Icon name="x" size={16} /></button></div>)}
        <div><button className="btn soft sm" onClick={() => store.put("achievement", { id: uuid(), text: "", tags: [], itemID: item.id, sourceRaw: "manual", isPinned: false, createdAt: isoNow(), updatedAt: isoNow() })}><Icon name="plus" size={15} />Add achievement</button></div>
        <div style={{ display: "flex", justifyContent: "space-between", marginTop: 6 }}><button className="btn danger" onClick={() => setConfirm(true)}>Delete {kind.singular}</button><button className="btn" onClick={onClose}>Done</button></div>
      </div>
      {confirm && <Confirm title={`Delete this ${kind.singular}?`} text="Its achievements stay in your list but are no longer linked to it." action="Delete" onClose={() => setConfirm(false)} onYes={() => { store.remove("careerItem", item.id); onClose(); }} />}
    </Modal>
  );
}

function Achievements({ achievements, items }: { achievements: any[]; items: any[] }) {
  const [text, setText] = useState("");
  const label = (a: any) => { const i = items.find((x) => x.id === (a.itemID ?? "").toUpperCase()); return i ? [i.title, i.organization].filter(Boolean).join(", ") : "General"; };
  return (
    <>
      <div className="card pad stack">
        <h3>Log a win</h3>
        <textarea className="textarea" rows={3} placeholder="Cut report time from two days to two hours by automating the export." value={text} onChange={(e) => setText(e.target.value)} />
        <div><button className="btn sm" disabled={!text.trim()} onClick={() => { store.put("achievement", { id: uuid(), text: text.trim(), tags: [], itemID: null, sourceRaw: "journal", isPinned: false, createdAt: isoNow(), updatedAt: isoNow() }); setText(""); }}>Save achievement</button></div>
      </div>
      {achievements.length === 0 ? <Empty icon="sparkle" title="No achievements yet" text="Write down results as they happen. You'll thank yourself at resume time." /> :
        <div className="list-rows">{achievements.filter((a) => String(a.text).trim()).map((a) => (
          <div key={a.id} className="lrow" style={{ cursor: "default" }}><span style={{ flex: 1 }}><b style={{ fontWeight: 560 }}>{a.text}</b><small>{label(a)}</small></span>
            <button className="iconbtn" title={a.isPinned ? "Unpin" : "Pin to every resume"} style={{ color: a.isPinned ? "var(--accent)" : undefined }} onClick={() => store.put("achievement", { ...a, isPinned: !a.isPinned })}><Icon name="target" size={18} /></button>
            <button className="iconbtn" aria-label="Delete" onClick={() => store.remove("achievement", a.id)}><Icon name="trash" size={17} /></button></div>))}</div>}
    </>
  );
}

function Skills({ skills }: { skills: any[] }) {
  const [name, setName] = useState(""), [group, setGroup] = useState("Skills");
  const groups = [...new Set(skills.map((s) => s.group || "Skills"))];
  const add = () => { const n = name.trim(); if (!n) return; store.put("careerSkill", { id: uuid(), name: n, group: group.trim() || "Skills", updatedAt: isoNow() }); setName(""); };
  return (
    <>
      <div className="card pad"><div className="row" style={{ alignItems: "flex-end" }}>
        <Field label="Skill" value={name} onChange={setName} placeholder="Figma" /><Field label="Group" value={group} onChange={setGroup} />
        <button className="btn" style={{ flex: "none" }} disabled={!name.trim()} onClick={add}>Add</button></div></div>
      {groups.map((g) => <div key={g} className="card pad stack" style={{ gap: 10 }}><h3>{g}</h3>
        <div className="chips">{skills.filter((s) => (s.group || "Skills") === g).map((s) => <span key={s.id} className="chip">{s.name}<button className="iconbtn" style={{ padding: 0 }} aria-label={`Remove ${s.name}`} onClick={() => store.remove("careerSkill", s.id)}><Icon name="x" size={14} /></button></span>)}</div></div>)}
    </>
  );
}
