import { useEffect, useMemo, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { Confirm, Field, Menu, Seg, toast, useSortable } from "../components/ui";
import { Icon } from "../components/Icon";
import { ResumeSheet, Scaled } from "../components/ResumeSheet";
import { store, useDoc } from "../lib/store";
import { SECTION_KINDS, TEMPLATES, type Item, type Resume, type Section } from "../lib/types";
import { blankItem, blankSection, clone, photoToBase64, resumeText, uuid } from "../lib/util";
import { coverage } from "../lib/ats";
import { runAi } from "../lib/ai";
import { auth } from "../lib/auth";
import { sampleResume } from "../lib/sample";
import { FreeformCanvas, FreeformPanel, type Block } from "../components/Freeform";

const SWATCHES = ["#4F46E5", "#0EA5E9", "#059669", "#D97706", "#DC2626", "#DB2777", "#7C3AED", "#111827"];
type Tab = "content" | "design" | "match";

export function Editor({ id, go }: { id: string; go: (hash: string) => void }) {
  const stored = useDoc<Resume>("resume", id);
  const [tab, setTab] = useState<Tab>("content");
  const [zoom, setZoom] = useState(1);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [sel, setSel] = useState<string | null>(null);
  const r = useMemo(() => stored ? withUids(stored) : undefined, [stored]);
  // Give list keys a stable home the first time a synced resume is opened. This is not an edit.
  useEffect(() => { if (stored && r && r !== stored) store.put("resume", r, false); }, [stored, r]);
  if (!r) return <div className="page"><div className="empty"><h2>That resume isn't here</h2><p style={{ margin: "8px 0 16px" }}>It may have been deleted on another device.</p><button className="btn" onClick={() => go("#/resumes")}>Back to resumes</button></div></div>;

  const update = (fn: (draft: Resume) => void) => { const d = clone(stored!); fn(d); store.put("resume", d); };
  const freeform = r.layoutMode === "freeform";

  return (
    <div className="editor">
      <div className="ed-left">
        <div className="ed-top">
          <button className="iconbtn" aria-label="Back" onClick={() => go("#/resumes")}><Icon name="back" /></button>
          <input value={r.title} onChange={(e) => update((d) => { d.title = e.target.value; })} aria-label="Resume title" />
          <Menu items={[
            { label: "Duplicate", icon: "copy", onClick: () => { const c = clone(r); c.id = uuid(); c.title += " copy"; store.put("resume", c); go("#/resumes/" + c.id); } },
            { label: "Print or save as PDF", icon: "print", onClick: () => window.print() },
            null,
            { label: "Delete…", icon: "trash", danger: true, onClick: () => setConfirmDelete(true) }
          ]} />
        </div>
        <div className="ed-tabs"><Seg<Tab> value={tab} onChange={setTab} options={[{ id: "content", label: "Content" }, { id: "design", label: "Design" }, { id: "match", label: "Job match" }]} /></div>
        <div className="ed-scroll">
          {freeform && <FreeformPanel r={r} sel={sel} setSel={setSel} setBlocks={(blocks) => update((d) => { d.blocks = blocks; })} setPage={(f) => update((d) => { d.theme.pageFormat = f; })} />}
          {!freeform && tab === "content" && <Content r={r} update={update} />}
          {!freeform && tab === "design" && <Design r={r} update={update} />}
          {!freeform && tab === "match" && <Match r={r} />}
        </div>
      </div>
      <div className="ed-right">
        <div className="ed-bar">
          <span className="muted small">Live preview</span><span className="grow" />
          <input type="range" min={0.5} max={1.2} step={0.05} value={zoom} onChange={(e) => setZoom(Number(e.target.value))} style={{ width: 120 }} aria-label="Zoom" />
          <button className="btn soft sm" onClick={() => window.print()}><Icon name="print" size={16} />Save as PDF</button>
        </div>
        <div className="stage">{freeform ? <FreeformStage r={r} zoom={zoom} sel={sel} setSel={setSel} onChange={(blocks) => update((d) => { d.blocks = blocks; })} /> : <PreviewFit r={r} zoom={zoom} />}</div>
      </div>
      {createPortal(<><style>{`@page { size: ${r.theme.pageFormat === "a4" ? "A4" : "Letter"}; margin: 0; }`}</style><ResumeSheet r={r} /></>, document.getElementById("print-root")!)}
      {confirmDelete && <Confirm title="Delete this resume?" text="This removes it here and, after your next sync, everywhere you're signed in." action="Delete" onClose={() => setConfirmDelete(false)} onYes={() => { store.remove("resume", r.id); go("#/resumes"); }} />}
    </div>
  );
}

function FreeformStage({ r, zoom, sel, setSel, onChange }: { r: Resume; zoom: number; sel: string | null; setSel: (id: string | null) => void; onChange: (b: Block[]) => void }) {
  const [w, setW] = useState(0);
  const pageW = (r.theme.pageFormat === "a4" ? 595.28 : 612) * (96 / 72);
  const ro = (el: HTMLDivElement | null) => { if (el && !w) { new ResizeObserver(() => setW(el.clientWidth)).observe(el); } };
  const k = Math.min(1, (w || pageW) / pageW) * zoom;
  return <div ref={ro} style={{ width: "100%", display: "flex", justifyContent: "center" }}><FreeformCanvas r={r} scale={k} selected={sel} onSelect={setSel} onChange={onChange} /></div>;
}

function PreviewFit({ r, zoom }: { r: Resume; zoom: number }) {
  const pageW = r.theme.pageFormat === "a4" ? 793.7 : 816;
  const ref = useRef<HTMLDivElement>(null);
  // Fit to the available width at zoom 1, never larger than the real page.
  const [w, setW] = useState(0);
  const set = (el: HTMLDivElement | null) => {
    (ref as any).current = el;
    if (el && !w) { const ro = new ResizeObserver(() => setW(el.clientWidth)); ro.observe(el); }
  };
  const k = Math.min(1, (w || pageW) / pageW) * zoom;
  return (
    <div ref={set} style={{ width: "100%", display: "flex", justifyContent: "center" }}>
      <div style={{ width: pageW * k, height: (r.theme.pageFormat === "a4" ? 1122.5 : 1056) * k }}>
        <div style={{ width: pageW, transform: `scale(${k})`, transformOrigin: "top left" }}><ResumeSheet r={r} /></div>
      </div>
    </div>
  );
}

function withUids(r: Resume): Resume {
  if (r.sections.every((s) => s.uid && s.items.every((i) => i.uid))) return r;
  const c = clone(r);
  c.sections.forEach((s) => { s.uid ||= uuid(); s.items.forEach((i) => { i.uid ||= uuid(); i.bullets ||= []; }); });
  return c;
}

type Upd = (fn: (d: Resume) => void) => void;

// MARK: Content tab
function Content({ r, update }: { r: Resume; update: Upd }) {
  const p = r.person;
  const sortable = useSortable(r.sections, (next) => update((d) => { d.sections = next.map((s) => d.sections.find((x) => (x.uid ?? "") === (s.uid ?? ""))!).filter(Boolean); }), "section");
  const photoInput = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const ai = async (key: string, task: string, input: Parameters<typeof runAi>[1], apply: (res: Awaited<ReturnType<typeof runAi>>) => void) => {
    setBusy(key);
    try { apply(await runAi(task, input)); } catch (e) { toast(e instanceof Error ? e.message : "AI didn't answer.", true); }
    setBusy(null);
  };
  const context = resumeText(r).slice(0, 4500);
  const spark = (key: string, onClick: () => void) => <button className="iconbtn" title={auth.signedIn ? "Improve with AI" : "Sign in to use AI"} disabled={busy === key} onClick={onClick}><Icon name="sparkle" size={17} /></button>;

  return (
    <>
      <div className="card pad stack">
        <div style={{ display: "flex", gap: 14, alignItems: "center" }}>
          <button className="avatar" style={{ width: 64, height: 64, border: 0, overflow: "hidden", padding: 0 }} onClick={() => photoInput.current?.click()} aria-label="Change photo">
            {r.photo ? <img alt="" src={`data:image/jpeg;base64,${r.photo}`} style={{ width: "100%", height: "100%", objectFit: "cover" }} /> : <Icon name="user" size={26} />}
          </button>
          <input ref={photoInput} type="file" accept="image/*" hidden onChange={async (e) => {
            const f = e.target.files?.[0]; e.target.value = ""; if (!f) return;
            try { const b = await photoToBase64(f); update((d) => { d.photo = b; }); } catch (err) { toast((err as Error).message, true); }
          }} />
          <div style={{ flex: 1 }}><b>Your details</b><div className="muted small">Add a photo if your region's norms call for one.</div></div>
          {r.photo && <button className="btn ghost sm" onClick={() => update((d) => { d.photo = null; })}>Remove photo</button>}
        </div>
        <Field label="Full name" value={p.fullName} onChange={(v) => update((d) => { d.person.fullName = v; })} placeholder="Jordan Rivera" />
        <Field label="Headline" value={p.headline} placeholder="For example, Registered nurse" onChange={(v) => update((d) => { d.person.headline = v; })}
          trailing={spark("headline", () => ai("headline", "headline", { context, text: p.headline }, (x) => update((d) => { d.person.headline = x.text; })))} />
        <div className="row"><Field label="Email" type="email" value={p.email} onChange={(v) => update((d) => { d.person.email = v; })} /><Field label="Phone" type="tel" value={p.phone} onChange={(v) => update((d) => { d.person.phone = v; })} /></div>
        <Field label="Location" value={p.location} onChange={(v) => update((d) => { d.person.location = v; })} />
        {p.links.map((l, i) => (
          <div className="row" key={l.id ?? i} style={{ alignItems: "flex-end" }}>
            <Field label="Link label" value={l.label} onChange={(v) => update((d) => { d.person.links[i].label = v; })} />
            <Field label="Address" value={l.url} onChange={(v) => update((d) => { d.person.links[i].url = v; })} />
            <button className="iconbtn" aria-label="Remove link" style={{ flex: "none" }} onClick={() => update((d) => { d.person.links.splice(i, 1); })}><Icon name="x" /></button>
          </div>
        ))}
        <div><button className="btn soft sm" onClick={() => update((d) => { d.person.links.push({ id: uuid(), label: "", url: "" }); })}><Icon name="plus" size={16} />Add link</button></div>
      </div>

      {r.sections.map((s, si) => (
        <div key={s.uid ?? si} data-drag-row className={"sec" + (sortable.over === si ? " dragover" : "")} {...sortable.props(si)}>
          <div className="sec-head">
            <span className="grip" title="Drag to reorder" {...sortable.grip(si)}><Icon name="grip" size={18} /></span>
            <input value={s.title} aria-label="Section title" onChange={(e) => update((d) => { d.sections[si].title = e.target.value; })} />
            <button className="iconbtn" title={s.isVisible ? "Hide section" : "Show section"} onClick={() => update((d) => { d.sections[si].isVisible = !d.sections[si].isVisible; })}><Icon name={s.isVisible ? "eye" : "eyeoff"} size={18} /></button>
            <Menu items={[{ label: "Delete section", icon: "trash", danger: true, onClick: () => update((d) => { d.sections.splice(si, 1); }) }]} />
          </div>
          {s.isVisible && <SectionBody s={s} si={si} update={update} ai={ai} busy={busy} context={context} />}
        </div>
      ))}
      <AddSection onAdd={(kind) => update((d) => { d.sections.push(blankSection(kind, SECTION_KINDS[kind].title)); })} />
    </>
  );
}

function AddSection({ onAdd }: { onAdd: (kind: string) => void }) {
  const [open, setOpen] = useState(false);
  return (
    <div style={{ position: "relative" }}>
      <button className="btn soft" style={{ width: "100%" }} onClick={() => setOpen(!open)}><Icon name="plus" size={18} />Add section</button>
      {open && <div className="menu" style={{ left: 0, right: 0, bottom: "110%" }}>
        {Object.entries(SECTION_KINDS).map(([k, v]) => <button key={k} onClick={() => { setOpen(false); onAdd(k); }}>{v.title}</button>)}
      </div>}
    </div>
  );
}

function SectionBody({ s, si, update, ai, busy, context }: {
  s: Section; si: number; update: Upd; busy: string | null; context: string;
  ai: (key: string, task: string, input: Parameters<typeof runAi>[1], apply: (res: Awaited<ReturnType<typeof runAi>>) => void) => void;
}) {
  const meta = SECTION_KINDS[s.kind] ?? SECTION_KINDS.custom;
  const sortable = useSortable(s.items, (next) => update((d) => { d.sections[si].items = next.map((i) => d.sections[si].items.find((x) => x.uid === i.uid)!).filter(Boolean); }), "item" + si);
  const set = (ii: number, fn: (i: Item) => void) => update((d) => fn(d.sections[si].items[ii]));

  if (s.kind === "summary") {
    const it = s.items[0] ?? blankItem();
    const text = [it.headline, ...it.bullets].filter(Boolean).join("\n");
    return (
      <div className="sec-body">
        <Field label="Summary" multiline rows={5} value={text} onChange={(v) => update((d) => { const t = d.sections[si]; if (!t.items[0]) t.items.push(blankItem()); t.items[0].headline = v; t.items[0].bullets = []; })}
          trailing={<button className="btn soft sm" disabled={busy === "summary"} onClick={() => ai("summary", "summary", { context, text }, (x) => update((d) => { const t = d.sections[si]; if (!t.items[0]) t.items.push(blankItem()); t.items[0].headline = x.text; t.items[0].bullets = []; }))}><Icon name="sparkle" size={15} />{busy === "summary" ? "Writing…" : "Write with AI"}</button>} />
      </div>
    );
  }

  return (
    <div className="sec-body">
      {s.items.map((it, ii) => (
        <div key={it.uid ?? ii} data-drag-row className={"itembox" + (sortable.over === ii ? " dragover" : "")} {...sortable.props(ii)}>
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <span className="grip" title="Drag to reorder" {...sortable.grip(ii)}><Icon name="grip" size={16} /></span>
            <b className="small" style={{ flex: 1 }}>{it.headline || `New ${meta.noun}`}</b>
            <button className="iconbtn" aria-label="Remove" onClick={() => update((d) => { d.sections[si].items.splice(ii, 1); })}><Icon name="trash" size={16} /></button>
          </div>
          <Field label={meta.headline} value={it.headline} onChange={(v) => set(ii, (x) => { x.headline = v; })} />
          {s.kind !== "skills" && <Field label={meta.sub} value={it.subheadline ?? ""} onChange={(v) => set(ii, (x) => { x.subheadline = v; })} />}
          {(meta.dates || meta.location) && (
            <div className="row">
              {meta.dates && <><Field label="Start" type="month" value={monthValue(it.startDate)} onChange={(v) => set(ii, (x) => { x.startDate = fromMonth(v); })} />
                <Field label="End (blank = present)" type="month" value={monthValue(it.endDate)} onChange={(v) => set(ii, (x) => { x.endDate = fromMonth(v); })} /></>}
              {meta.location && <Field label="Location" value={it.location ?? ""} onChange={(v) => set(ii, (x) => { x.location = v; })} />}
            </div>
          )}
          <Bullets s={s} si={si} ii={ii} label={meta.bullets} update={update} ai={ai} busy={busy} />
        </div>
      ))}
      <div><button className="btn soft sm" onClick={() => update((d) => { d.sections[si].items.push(blankItem()); })}><Icon name="plus" size={16} />Add {meta.noun}</button></div>
    </div>
  );
}

function Bullets({ s, si, ii, label, update, ai, busy }: {
  s: Section; si: number; ii: number; label: string; update: Upd; busy: string | null;
  ai: (key: string, task: string, input: Parameters<typeof runAi>[1], apply: (res: Awaited<ReturnType<typeof runAi>>) => void) => void;
}) {
  const bullets = s.items[ii].bullets;
  // Bullets have no ids, so reorder by index.
  const sortable = useSortable(bullets, (next) => update((d) => { d.sections[si].items[ii].bullets = next; }), `bullet${si}-${ii}`);
  return (
    <div className="stack" style={{ gap: 8 }}>
      <span className="small muted" style={{ fontWeight: 550 }}>{label}</span>
      {bullets.map((b, bi) => (
        <div key={bi} data-drag-row className={"bullet" + (sortable.over === bi ? " dragover" : "")} {...sortable.props(bi)}>
          <span className="grip" {...sortable.grip(bi)}><Icon name="grip" size={15} /></span>
          <textarea className="textarea" rows={1} value={b} aria-label="Bullet" onChange={(e) => update((d) => { d.sections[si].items[ii].bullets[bi] = e.target.value; })} />
          {s.kind !== "skills" && <button className="iconbtn" title={auth.signedIn ? "Improve with AI" : "Sign in to use AI"} disabled={busy === `b${si}${ii}${bi}` || !b.trim()}
            onClick={() => ai(`b${si}${ii}${bi}`, "improve", { text: b }, (x) => update((d) => { d.sections[si].items[ii].bullets[bi] = x.text; }))}><Icon name="sparkle" size={16} /></button>}
          <button className="iconbtn" aria-label="Remove bullet" onClick={() => update((d) => { d.sections[si].items[ii].bullets.splice(bi, 1); })}><Icon name="x" size={16} /></button>
        </div>
      ))}
      <div><button className="btn ghost sm" onClick={() => update((d) => { d.sections[si].items[ii].bullets.push(""); })}><Icon name="plus" size={15} />Add {s.kind === "skills" ? "skill" : "bullet"}</button></div>
    </div>
  );
}

const monthValue = (iso?: string | null) => (iso ? iso.slice(0, 7) : "");
const fromMonth = (v: string): string | null => (/^\d{4}-\d{2}$/.test(v) ? `${v}-01T00:00:00Z` : null);

// MARK: Design tab
function Design({ r, update }: { r: Resume; update: Upd }) {
  const t = r.theme;
  const sample = useMemo(() => sampleResume(), []);
  const set = (fn: (th: Resume["theme"]) => void) => update((d) => fn(d.theme));
  return (
    <>
      <div className="card pad stack">
        <h3>Template</h3>
        <div className="tplgrid">
          {TEMPLATES.map((tp) => (
            <button key={tp.id} className={"tpl" + (t.template === tp.id ? " on" : "")} onClick={() => set((x) => { x.template = tp.id; })}>
              <div className="mini"><Scaled r={{ ...sample, theme: { ...t, template: tp.id } }} /></div>{tp.name}
            </button>
          ))}
        </div>
        <span className="small muted">The phone apps have eight more templates. Resumes using them are drawn with the closest match here.</span>
      </div>
      <div className="card pad stack">
        <h3>Colour</h3>
        <div className="swatches">
          {SWATCHES.map((c) => <button key={c} aria-label={c} className={"swatch" + (t.accentHex.toLowerCase() === c.toLowerCase() ? " on" : "")} style={{ background: c }} onClick={() => set((x) => { x.accentHex = c; })} />)}
          <input type="color" aria-label="Custom colour" value={/^#[0-9a-f]{6}$/i.test(t.accentHex) ? t.accentHex : "#4F46E5"} onChange={(e) => set((x) => { x.accentHex = e.target.value.toUpperCase(); })} style={{ width: 32, height: 32, border: 0, background: "none", padding: 0 }} />
        </div>
        <label style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>Gradient on banners and sidebars<input className="switch" type="checkbox" checked={t.useGradient} onChange={(e) => set((x) => { x.useGradient = e.target.checked; })} /></label>
      </div>
      <div className="card pad stack">
        <h3>Page</h3>
        <Seg value={t.pageFormat} onChange={(v) => set((x) => { x.pageFormat = v; })} options={[{ id: "usLetter", label: "US Letter" }, { id: "a4", label: "A4" }]} />
        <Slider label="Text size" value={t.bodySize} min={9} max={13} step={0.5} unit="pt" onChange={(v) => set((x) => { x.bodySize = v; })} />
        <Slider label="Margins" value={t.marginPt} min={24} max={72} step={2} unit="pt" onChange={(v) => set((x) => { x.marginPt = v; })} />
      </div>
    </>
  );
}
function Slider({ label, value, min, max, step, unit, onChange }: { label: string; value: number; min: number; max: number; step: number; unit: string; onChange: (v: number) => void }) {
  return <label className="stack" style={{ gap: 6 }}><span className="small" style={{ display: "flex", justifyContent: "space-between" }}>{label}<span className="muted">{value}{unit}</span></span><input type="range" min={min} max={max} step={step} value={value} onChange={(e) => onChange(Number(e.target.value))} /></label>;
}

// MARK: Job match tab
function Match({ r }: { r: Resume }) {
  const [jd, setJd] = useState("");
  const [busy, setBusy] = useState(false);
  const text = resumeText(r);
  const res = useMemo(() => (jd.trim().length > 30 ? coverage(jd, text) : null), [jd, text]);
  const color = !res ? undefined : res.score >= 70 ? "var(--ok)" : res.score >= 40 ? "var(--warn)" : "var(--danger)";
  return (
    <>
      <div className="card pad stack">
        <h3>Paste a job description</h3>
        <p className="muted small">See which words the job leans on and which ones your resume already says. Nothing leaves your browser.</p>
        <textarea className="textarea" rows={9} placeholder="Paste the job posting here…" value={jd} onChange={(e) => setJd(e.target.value)} />
      </div>
      {res && (
        <div className="card pad stack">
          <div style={{ display: "flex", gap: 18, alignItems: "center" }}>
            <div className="ring" style={{ ["--p" as string]: res.score, ["--c" as string]: color }} data-label={`${res.score}%`} />
            <div><b>{res.score >= 70 ? "Strong match" : res.score >= 40 ? "Getting there" : "Needs work"}</b>
              <div className="muted small">{res.results.filter((k) => k.found).length} of {res.results.length} key words found. Add the missing ones only where they're true.</div></div>
          </div>
          <div><div className="small muted" style={{ marginBottom: 6, fontWeight: 600 }}>Missing</div>
            <div className="chips">{res.results.filter((k) => !k.found).map((k) => <span key={k.keyword} className="chip miss">{k.keyword}</span>)}{res.results.every((k) => k.found) && <span className="muted small">Nothing missing.</span>}</div></div>
          <div><div className="small muted" style={{ marginBottom: 6, fontWeight: 600 }}>Found</div>
            <div className="chips">{res.results.filter((k) => k.found).map((k) => <span key={k.keyword} className="chip ok">{k.keyword}</span>)}</div></div>
          <button className="btn soft sm" disabled={busy} onClick={async () => {
            setBusy(true);
            try { const x = await runAi("job_keywords", { jobDescription: jd }); navigator.clipboard?.writeText(x.lines.join(", ")); toast("AI keywords copied: " + x.lines.slice(0, 6).join(", ") + "…"); }
            catch (e) { toast(e instanceof Error ? e.message : "AI didn't answer.", true); }
            setBusy(false);
          }}><Icon name="sparkle" size={15} />{busy ? "Reading…" : "Ask AI for the key skills"}</button>
        </div>
      )}
    </>
  );
}
