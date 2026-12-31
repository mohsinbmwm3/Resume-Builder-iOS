import { useMemo, useState } from "react";
import { createPortal } from "react-dom";
import { Confirm, Empty, Field, Menu, PageHead, Seg, toast } from "../components/ui";
import { Icon } from "../components/Icon";
import { store, useDoc, useDocs } from "../lib/store";
import { runAi } from "../lib/ai";
import { auth } from "../lib/auth";
import { clone, isoNow, msOf, relativeTime, resumeText, uuid } from "../lib/util";
import type { Resume } from "../lib/types";

const TONES = [{ id: "professional", label: "Professional" }, { id: "friendly", label: "Friendly" }, { id: "confident", label: "Confident" }];

export function Cover({ id, go }: { id?: string; go: (h: string) => void }) {
  const letters = useDocs<any>("coverLetter");
  const [deleting, setDeleting] = useState<any>(null);
  const create = () => {
    const resume = store.list<Resume>("resume")[0];
    const l = { id: uuid(), title: "Cover letter", companyName: "", role: "", hiringManager: "", jobDescription: "", body: "", toneRaw: "professional", styleRaw: "classic", accentHex: "#4F46E5", pageFormatRaw: "usLetter",
      resumeID: resume?.id ?? null, sender: resume?.person ?? { fullName: "", headline: "", email: "", phone: "", location: "", links: [] }, date: isoNow(), createdAt: isoNow(), updatedAt: isoNow() };
    store.put("coverLetter", l); go("#/cover/" + l.id);
  };
  if (id) return <LetterEditor id={id} go={go} />;
  return (
    <div className="page">
      <PageHead title="Cover letters" sub="Write one for each job, with or without AI."><button className="btn" onClick={create}><Icon name="plus" size={18} />New cover letter</button></PageHead>
      {letters.length === 0 ? <Empty icon="mail" title="No cover letters yet" text="Paste a job description and let AI draft a first version from your resume. You stay in charge of every word." action={<button className="btn" onClick={create}>Write a cover letter</button>} /> :
        <div className="list-rows">{letters.map((l) => (
          <div key={l.id} className="lrow" onClick={() => go("#/cover/" + l.id)}><span style={{ flex: 1 }}><b>{l.companyName || l.role ? [l.role, l.companyName].filter(Boolean).join(" at ") : l.title}</b><small>Edited {relativeTime(msOf(l.updatedAt))}{l.body ? ` · ${l.body.split(/\s+/).filter(Boolean).length} words` : " · empty"}</small></span>
            <Menu items={[{ label: "Delete…", icon: "trash", danger: true, onClick: () => setDeleting(l) }]} /></div>))}</div>}
      {deleting && <Confirm title="Delete this cover letter?" text="This can't be undone." action="Delete" onClose={() => setDeleting(null)} onYes={() => store.remove("coverLetter", deleting.id)} />}
    </div>
  );
}

function LetterEditor({ id, go }: { id: string; go: (h: string) => void }) {
  const l = useDoc<any>("coverLetter", id);
  const resumes = useDocs<Resume>("resume");
  const [busy, setBusy] = useState(false);
  const resume = useMemo(() => resumes.find((r) => r.id === (l?.resumeID ?? "").toUpperCase()), [resumes, l?.resumeID]);
  if (!l) return <div className="page"><Empty icon="mail" title="That letter isn't here" text="It may have been deleted on another device." action={<button className="btn" onClick={() => go("#/cover")}>Back</button>} /></div>;
  const set = (fn: (d: any) => void) => { const d = clone(l); fn(d); store.put("coverLetter", d); };
  const draft = async () => {
    setBusy(true);
    try {
      const context = resume ? resumeText(resume).slice(0, 4500) : `${l.sender?.fullName ?? ""}\n${l.sender?.headline ?? ""}`;
      const jd = l.jobDescription.trim() || `${l.role} at ${l.companyName}`;
      const x = await runAi("cover_letter", { context, jobDescription: jd, tone: l.toneRaw });
      set((d) => { d.body = x.text; });
    } catch (e) { toast(e instanceof Error ? e.message : "AI didn't answer.", true); }
    setBusy(false);
  };
  const dateText = new Date(l.date ?? Date.now()).toLocaleDateString("en-US", { month: "long", day: "numeric", year: "numeric" });
  const paper = (
    <div className={"sheet" + (l.pageFormatRaw === "a4" ? " a4" : "")} style={{ ["--ac" as string]: l.accentHex, padding: "1in", fontSize: "11pt", fontFamily: "Georgia, serif" }}>
      <div style={{ fontWeight: 700, fontSize: "1.3em" }}>{l.sender?.fullName}</div>
      <div style={{ color: "#555", fontSize: ".9em", marginBottom: "2em" }}>{[l.sender?.email, l.sender?.phone, l.sender?.location].filter(Boolean).join("  ·  ")}</div>
      <div style={{ marginBottom: "1.4em" }}>{dateText}</div>
      {(l.hiringManager || l.companyName) && <div style={{ marginBottom: "1.4em" }}>{l.hiringManager && <div>{l.hiringManager}</div>}{l.companyName && <div>{l.companyName}</div>}</div>}
      <div style={{ whiteSpace: "pre-wrap" }}>{l.body}</div>
    </div>
  );
  return (
    <div className="editor">
      <div className="ed-left">
        <div className="ed-top"><button className="iconbtn" aria-label="Back" onClick={() => go("#/cover")}><Icon name="back" /></button><input value={l.title} onChange={(e) => set((d) => { d.title = e.target.value; })} aria-label="Title" />
          <Menu items={[{ label: "Print or save as PDF", icon: "print", onClick: () => window.print() }, null, { label: "Delete…", icon: "trash", danger: true, onClick: () => { store.remove("coverLetter", l.id); go("#/cover"); } }]} /></div>
        <div className="ed-scroll">
          <div className="card pad stack">
            <h3>The job</h3>
            <div className="row"><Field label="Company" value={l.companyName} onChange={(v) => set((d) => { d.companyName = v; })} /><Field label="Role" value={l.role} onChange={(v) => set((d) => { d.role = v; })} /></div>
            <Field label="Hiring manager (optional)" value={l.hiringManager} onChange={(v) => set((d) => { d.hiringManager = v; })} />
            <Field label="Job description (optional)" multiline rows={5} value={l.jobDescription} onChange={(v) => set((d) => { d.jobDescription = v; })} />
            <label className="field"><span>Use details from</span><select className="select" value={l.resumeID ?? ""} onChange={(e) => { const r = resumes.find((x) => x.id === e.target.value); set((d) => { d.resumeID = e.target.value || null; if (r) d.sender = clone(r.person); }); }}>
              <option value="">No resume</option>{resumes.map((r) => <option key={r.id} value={r.id}>{r.title}</option>)}</select></label>
          </div>
          <div className="card pad stack">
            <h3>Letter</h3>
            <Seg value={l.toneRaw} onChange={(v) => set((d) => { d.toneRaw = v; })} options={TONES} />
            <button className="btn" disabled={busy || (!l.jobDescription.trim() && !l.role.trim())} onClick={draft}><Icon name="sparkle" size={17} />{busy ? "Writing…" : l.body ? "Write a new draft" : "Write with AI"}</button>
            {!auth.signedIn && <p className="muted small">Sign in (free) to use AI. You can always write the letter yourself.</p>}
            <textarea className="textarea" rows={14} value={l.body} placeholder="Your letter…" onChange={(e) => set((d) => { d.body = e.target.value; })} />
          </div>
        </div>
      </div>
      <div className="ed-right"><div className="ed-bar"><span className="muted small">Live preview</span><span className="grow" /><button className="btn soft sm" onClick={() => window.print()}><Icon name="print" size={16} />Save as PDF</button></div>
        <div className="stage"><div style={{ width: 816 * 0.62, height: 1056 * 0.62 }}><div style={{ width: 816, transform: "scale(.62)", transformOrigin: "top left" }}>{paper}</div></div></div></div>
      {createPortal(<><style>{`@page { size: ${l.pageFormatRaw === "a4" ? "A4" : "Letter"}; margin: 0; }`}</style>{paper}</>, document.getElementById("print-root")!)}
    </div>
  );
}
