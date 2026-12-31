import { useState } from "react";
import { Confirm, Drawer, Empty, Field, PageHead, toast } from "../components/ui";
import { Icon } from "../components/Icon";
import { store, useDocs } from "../lib/store";
import { APPLICATION_STATUSES, type Resume } from "../lib/types";
import { clone, isoNow, relativeTime, msOf, uuid } from "../lib/util";
import { coverage } from "../lib/ats";
import { resumeText } from "../lib/util";

export function Applications() {
  const apps = useDocs<any>("application");
  const resumes = useDocs<Resume>("resume");
  const [open, setOpen] = useState<string | null>(null);
  const [over, setOver] = useState<string | null>(null);
  const create = (status = "wishlist") => {
    const a = { id: uuid(), company: "", role: "", statusRaw: status, appliedDate: status === "applied" ? isoNow() : null, jobURL: "", location: "", salary: "", notes: "", jobDescription: "", resumeID: null, resumeTitle: "", rounds: [], createdAt: isoNow(), updatedAt: isoNow() };
    store.put("application", a); setOpen(a.id);
  };
  const move = (id: string, status: string) => {
    const a = store.get<any>("application", id); if (!a || a.statusRaw === status) return;
    store.put("application", { ...a, statusRaw: status, appliedDate: status === "applied" && !a.appliedDate ? isoNow() : a.appliedDate });
  };
  const active = apps.filter((a) => ["applied", "interviewing"].includes(a.statusRaw)).length;
  return (
    <div className="page" style={{ maxWidth: "none" }}>
      <PageHead title="Applications" sub={apps.length ? `${apps.length} tracked · ${active} in progress` : "Track every job from wishlist to offer"}>
        <button className="btn" onClick={() => create()}><Icon name="plus" size={18} />Add application</button>
      </PageHead>
      {apps.length === 0 ? <Empty icon="kanban" title="Nothing tracked yet" text="Add a job you're interested in, then drag it across the board as things move along." action={<button className="btn" onClick={() => create()}>Add your first</button>} /> :
        <div className="board">
          {APPLICATION_STATUSES.map((st) => {
            const col = apps.filter((a) => a.statusRaw === st.raw);
            return (
              <div key={st.raw} className={"col" + (over === st.raw ? " over" : "")}
                onDragOver={(e) => { if (e.dataTransfer.types.includes("text/x-app")) { e.preventDefault(); setOver(st.raw); } }}
                onDragLeave={() => setOver((o) => (o === st.raw ? null : o))}
                onDrop={(e) => { e.preventDefault(); setOver(null); move(e.dataTransfer.getData("text/x-app"), st.raw); }}>
                <div className="col-h"><span className="dot" style={{ background: st.color }} />{st.label}<span className="n">{col.length}</span></div>
                {col.map((a) => (
                  <div key={a.id} className="appcard" draggable onDragStart={(e) => { e.dataTransfer.setData("text/x-app", a.id); e.dataTransfer.effectAllowed = "move"; }} onClick={() => setOpen(a.id)}>
                    <b>{a.role || "Untitled role"}</b><small>{a.company || "Company"}{a.location ? ` · ${a.location}` : ""}</small>
                    {(a.salary || a.appliedDate) && <div className="small muted" style={{ marginTop: 8 }}>{a.salary}{a.salary && a.appliedDate ? " · " : ""}{a.appliedDate ? `Applied ${relativeTime(msOf(a.appliedDate))}` : ""}</div>}
                  </div>
                ))}
                <button className="btn ghost sm" style={{ width: "100%", borderStyle: "dashed" }} onClick={() => create(st.raw)}><Icon name="plus" size={15} />Add</button>
              </div>
            );
          })}
        </div>}
      {open && store.get("application", open) && <Detail id={open} resumes={resumes} onClose={() => setOpen(null)} />}
    </div>
  );
}

function Detail({ id, resumes, onClose }: { id: string; resumes: Resume[]; onClose: () => void }) {
  const a = useDocs<any>("application").find((x) => x.id === id.toUpperCase());
  const [confirm, setConfirm] = useState(false);
  if (!a) return null;
  const set = (fn: (d: any) => void) => { const d = clone(a); fn(d); store.put("application", d); };
  const resume = resumes.find((r) => r.id === (a.resumeID ?? "").toUpperCase());
  const match = resume && a.jobDescription.trim().length > 30 ? coverage(a.jobDescription, resumeText(resume)) : null;
  return (
    <Drawer onClose={onClose}>
      <div style={{ display: "flex", alignItems: "center", marginBottom: 16 }}><h2 style={{ flex: 1 }}>{a.role || "New application"}</h2><button className="iconbtn" aria-label="Close" onClick={onClose}><Icon name="x" /></button></div>
      <div className="stack">
        <div className="row"><Field label="Role" value={a.role} onChange={(v) => set((d) => { d.role = v; })} /><Field label="Company" value={a.company} onChange={(v) => set((d) => { d.company = v; })} /></div>
        <label className="field"><span>Status</span><select className="select" value={a.statusRaw} onChange={(e) => set((d) => { d.statusRaw = e.target.value; if (e.target.value === "applied" && !d.appliedDate) d.appliedDate = isoNow(); })}>
          {APPLICATION_STATUSES.map((s) => <option key={s.raw} value={s.raw}>{s.label}</option>)}</select></label>
        <div className="row"><Field label="Location" value={a.location} onChange={(v) => set((d) => { d.location = v; })} /><Field label="Salary" value={a.salary} onChange={(v) => set((d) => { d.salary = v; })} /></div>
        <Field label="Job link" type="url" value={a.jobURL} onChange={(v) => set((d) => { d.jobURL = v; })} trailing={a.jobURL && /^https?:\/\//.test(a.jobURL) ? <a href={a.jobURL} target="_blank" rel="noreferrer noopener" className="small">Open ↗</a> : null} />
        <label className="field"><span>Resume used</span><select className="select" value={a.resumeID ?? ""} onChange={(e) => { const r = resumes.find((x) => x.id === e.target.value); set((d) => { d.resumeID = e.target.value || null; d.resumeTitle = r?.title ?? ""; }); }}>
          <option value="">None</option>{resumes.map((r) => <option key={r.id} value={r.id}>{r.title}</option>)}</select></label>
        <Field label="Job description" multiline rows={5} value={a.jobDescription} onChange={(v) => set((d) => { d.jobDescription = v; })} />
        {match && <div className="chip" style={{ alignSelf: "flex-start", background: "var(--accent-soft)", color: "var(--accent)" }}><Icon name="target" size={15} />Resume matches {match.score}% of the key words</div>}
        <Field label="Notes" multiline rows={4} value={a.notes} onChange={(v) => set((d) => { d.notes = v; })} />
        <h3>Interview rounds</h3>
        {a.rounds.map((rd: any, i: number) => (
          <div key={rd.id ?? i} className="itembox">
            <div className="row" style={{ alignItems: "flex-end" }}>
              <Field label="Round" value={rd.name} onChange={(v) => set((d) => { d.rounds[i].name = v; })} />
              <Field label="Date" type="date" value={rd.date ? rd.date.slice(0, 10) : ""} onChange={(v) => set((d) => { d.rounds[i].date = v ? `${v}T12:00:00Z` : null; })} />
              <button className="iconbtn" style={{ flex: "none" }} aria-label="Remove round" onClick={() => set((d) => { d.rounds.splice(i, 1); })}><Icon name="trash" size={17} /></button>
            </div>
            <Field label="Notes" multiline rows={2} value={rd.notes} onChange={(v) => set((d) => { d.rounds[i].notes = v; })} />
          </div>
        ))}
        <div><button className="btn soft sm" onClick={() => set((d) => { d.rounds.push({ id: uuid(), name: `Interview ${d.rounds.length + 1}`, date: null, notes: "" }); })}><Icon name="plus" size={15} />Add round</button></div>
        <button className="btn danger" onClick={() => setConfirm(true)}>Delete application</button>
      </div>
      {confirm && <Confirm title="Delete this application?" text="This can't be undone." action="Delete" onClose={() => setConfirm(false)} onYes={() => { store.remove("application", a.id); onClose(); toast("Application deleted."); }} />}
    </Drawer>
  );
}
