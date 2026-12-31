import { useMemo, useRef, useState } from "react";
import { Confirm, Empty, Menu, Modal, PageHead, Seg, toast } from "../components/ui";
import { Icon } from "../components/Icon";
import { ResumeSheet, Scaled } from "../components/ResumeSheet";
import { store, useDocs } from "../lib/store";
import { TEMPLATES, type Resume } from "../lib/types";
import { clone, downloadText, isDoc, newResume, relativeTime, msOf, uuid } from "../lib/util";
import { sampleResume } from "../lib/sample";
import { resumeFromCareer } from "../lib/career";
import { freeformStart } from "../lib/freeform";

export function Resumes({ go }: { go: (h: string) => void }) {
  const resumes = useDocs<Resume>("resume");
  const [q, setQ] = useState("");
  const [creating, setCreating] = useState(false);
  const [deleting, setDeleting] = useState<Resume | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const shown = useMemo(() => resumes.filter((r) => r.title.toLowerCase().includes(q.toLowerCase()) || r.person?.fullName?.toLowerCase().includes(q.toLowerCase())), [resumes, q]);

  const importFile = async (f: File) => {
    try {
      const j = JSON.parse(await f.text());
      const list: any[] = Array.isArray(j?.resumes) ? j.resumes : isDoc(j) ? [j] : [];
      let n = 0;
      for (const x of list) {
        if (!isDoc(x) || !Array.isArray((x as any).sections)) continue;
        const copy = { ...clone(x), id: uuid() } as unknown as Resume;
        store.put("resume", copy); n++;
      }
      toast(n ? `Imported ${n} resume${n === 1 ? "" : "s"}.` : "That file has no resumes in it.", n === 0);
    } catch { toast("That file isn't a resume backup.", true); }
  };

  return (
    <div className="page">
      <PageHead title="Resumes" sub={resumes.length ? `${resumes.length} saved on this browser` : "Build one in minutes"}>
        <div style={{ position: "relative" }}>
          <input className="input" placeholder="Search" value={q} onChange={(e) => setQ(e.target.value)} style={{ width: 220, paddingLeft: 36 }} aria-label="Search resumes" />
          <span style={{ position: "absolute", left: 11, top: 10, color: "var(--muted)" }}><Icon name="search" size={18} /></span>
        </div>
        <Menu label="Resume options" items={[
          { label: "Import a backup…", icon: "upload", onClick: () => fileRef.current?.click() },
          { label: "Back up all resumes", icon: "download", onClick: () => resumes.length ? downloadText("Resume Builder backup.json", JSON.stringify({ schemaVersion: 1, exportedAt: new Date().toISOString(), app: "ResumeBuilder", resumes })) : toast("No resumes yet.", true) }
        ]} />
        <input ref={fileRef} type="file" accept="application/json,.json" hidden onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ""; if (f) void importFile(f); }} />
        <button className="btn" onClick={() => setCreating(true)}><Icon name="plus" size={18} />New resume</button>
      </PageHead>

      {resumes.length === 0 ? (
        <Empty icon="doc" title="Your first resume starts here" text="Start blank, or from a sample you can edit. Everything stays in this browser until you sign in and sync." action={<button className="btn" onClick={() => setCreating(true)}>Create a resume</button>} />
      ) : (
        <div className="grid">
          <button className="newcard" onClick={() => setCreating(true)}><span><Icon name="plus" size={28} /><br />New resume</span></button>
          {shown.map((r, i) => (
            <div key={r.id} className="rcard" style={{ animationDelay: `${Math.min(i, 8) * 35}ms` }} onClick={() => go("#/resumes/" + r.id)}>
              <div className="thumb"><Scaled r={r} /></div>
              <div className="meta">
                <div><b>{r.title || "Untitled resume"}</b><small>Edited {relativeTime(msOf(r.updatedAt))}</small></div>
                <span className="more"><Menu items={[
                  { label: "Open", icon: "doc", onClick: () => go("#/resumes/" + r.id) },
                  { label: "Duplicate", icon: "copy", onClick: () => { const c = clone(r); c.id = uuid(); c.title += " copy"; store.put("resume", c); } },
                  { label: "Export as JSON", icon: "download", onClick: () => downloadText(`${r.title}.json`, JSON.stringify({ schemaVersion: 1, app: "ResumeBuilder", resumes: [r] })) },
                  null,
                  { label: "Delete…", icon: "trash", danger: true, onClick: () => setDeleting(r) }
                ]} /></span>
              </div>
            </div>
          ))}
        </div>
      )}
      {resumes.length > 0 && shown.length === 0 && <div className="empty">No resume matches “{q}”.</div>}
      {creating && <NewResume onClose={() => setCreating(false)} go={go} />}
      {deleting && <Confirm title={`Delete “${deleting.title}”?`} text="This can't be undone. If you sync, it's removed from your other devices too." action="Delete" onClose={() => setDeleting(null)} onYes={() => store.remove("resume", deleting.id)} />}
    </div>
  );
}

function NewResume({ onClose, go }: { onClose: () => void; go: (h: string) => void }) {
  const [from, setFrom] = useState<"blank" | "sample" | "career" | "freeform">("blank");
  const [template, setTemplate] = useState("modern");
  const [jd, setJd] = useState("");
  const sample = useMemo(() => sampleResume(), []);
  const hasCareer = store.count("careerItem") > 0 || store.count("achievement") > 0;
  const create = () => {
    let r: Resume;
    if (from === "sample") r = { ...sampleResume(), title: "My resume" };
    else if (from === "career") r = resumeFromCareer(jd);
    else if (from === "freeform") r = freeformStart();
    else r = newResume();
    r.theme = { ...r.theme, template };
    store.put("resume", r);
    go("#/resumes/" + r.id);
  };
  return (
    <Modal onClose={onClose} wide>
      <h2>New resume</h2><p className="muted small" style={{ marginBottom: 18 }}>Pick a starting point and a look. You can change both later.</p>
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 26 }}>
        <div className="stack">
          <Seg value={from} onChange={setFrom} options={[{ id: "blank", label: "Blank" }, { id: "sample", label: "Sample" }, { id: "career", label: "From career" }, { id: "freeform", label: "Free-form" }]} />
          {from === "blank" && <p className="muted">Four empty sections: summary, experience, education and skills.</p>}
          {from === "freeform" && <p className="muted">A blank page where you place text and pictures anywhere you like. Works with phone free-form resumes too. The template choice doesn't apply.</p>}
          {from === "sample" && <p className="muted">A filled-in example so you can see how each section reads. Replace it with your own words.</p>}
          {from === "career" && (hasCareer
            ? <><p className="muted">Builds a resume from the jobs and achievements saved in your career profile. Paste a job description to pick the best-fitting achievements.</p>
                <textarea className="textarea" rows={6} placeholder="Job description (optional)" value={jd} onChange={(e) => setJd(e.target.value)} /></>
            : <p className="muted">Your career profile is empty. Add jobs and achievements in the Career tab first.</p>)}
          <div className="small muted" style={{ fontWeight: 600, marginTop: 6 }}>Template</div>
          <div className="chips">{TEMPLATES.map((t) => <button key={t.id} className={"chip pick" + (template === t.id ? " on" : "")} onClick={() => setTemplate(t.id)}>{t.name}</button>)}</div>
          <div style={{ display: "flex", gap: 10, marginTop: "auto" }}><button className="btn ghost" onClick={onClose}>Cancel</button><button className="btn" style={{ flex: 1 }} disabled={from === "career" && !hasCareer} onClick={create}>Create resume</button></div>
        </div>
        <div style={{ background: "var(--surface-2)", borderRadius: 14, padding: 16, display: "grid", placeItems: "start center" }}>
          <div style={{ width: 300 }}><Scaled r={{ ...sample, theme: { ...sample.theme, template } }} /></div>
        </div>
      </div>
    </Modal>
  );
}
