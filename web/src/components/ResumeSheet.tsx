import { useLayoutEffect, useRef, useState, type CSSProperties } from "react";
import type { Item, Resume, Section } from "../lib/types";
import { dateRange } from "../lib/util";
import { FreeformSheet } from "./Freeform";

const LAYOUT: Record<string, "modern" | "banner" | "sidebar" | "classic" | "compact" | "elegant"> = {
  modern: "modern", accent: "modern", timeline: "modern", spotlight: "modern", banner: "banner",
  sidebar: "sidebar", ribbon: "sidebar", profile: "sidebar", classic: "classic", plain: "classic", concise: "classic",
  compact: "compact", elegant: "elegant", executive: "elegant"
};
const isSidebarKind = (k: string) => k === "skills" || k === "education" || k === "achievements";

function SectionView({ s, onDark }: { s: Section; onDark?: boolean }) {
  const items = s.items.filter((i) => i.headline || i.subheadline || i.bullets.length);
  if (!s.isVisible || items.length === 0) return null;
  return (
    <section style={{ marginBottom: "1.1em" }}>
      <h2 className="sec-h">{s.title}</h2>
      {items.map((it, n) => <ItemView key={n} kind={s.kind} it={it} />)}
    </section>
  );
}

function ItemView({ kind, it }: { kind: string; it: Item }) {
  const dates = dateRange(it);
  if (kind === "summary") return <p className="para">{[it.headline, ...it.bullets].filter(Boolean).join("\n")}</p>;
  if (kind === "skills") return (
    <div className="item">
      {it.headline && <b>{it.headline}</b>}
      <div className="tags">{it.bullets.filter(Boolean).map((b, i) => <span key={i}>{b}</span>)}</div>
    </div>
  );
  return (
    <div className="item">
      <div className="item-top"><span><b>{it.headline}</b>{it.subheadline ? <span className="sub"> · {it.subheadline}</span> : null}</span>{dates && <span className="dates">{dates}</span>}</div>
      {it.location ? <div className="dates" style={{ whiteSpace: "normal" }}>{it.location}</div> : null}
      {it.bullets.length > 0 && <ul>{it.bullets.filter(Boolean).map((b, i) => <li key={i}>{b}</li>)}</ul>}
    </div>
  );
}

export function ResumeSheet({ r, className = "" }: { r: Resume; className?: string }) {
  if (r.layoutMode === "freeform") return <FreeformSheet r={r} />;
  const t = r.theme, layout = LAYOUT[t.template] ?? "modern";
  const p = r.person;
  const style = { "--ac": t.accentHex, "--m": `${t.marginPt}pt`, fontSize: `${t.bodySize}pt`, padding: layout === "sidebar" ? 0 : `${t.marginPt}pt`, ["--sp" as string]: t.spacingScale } as CSSProperties;
  const photo = r.photo ? <img className="photo" alt="" src={`data:image/jpeg;base64,${r.photo}`} /> : null;
  const contact = [p.email, p.phone, p.location, ...p.links.map((l) => l.url || l.label)].filter(Boolean);
  const head = (
    <>
      <h1>{p.fullName || "Your name"}</h1>
      {p.headline && <div className="headline">{p.headline}</div>}
      {contact.length > 0 && <div className="contact">{contact.map((c, i) => <span key={i}>{c}</span>)}</div>}
    </>
  );
  const page = `sheet t-${layout}${t.pageFormat === "a4" ? " a4" : ""} ${className}`;

  if (layout === "sidebar") {
    const left = r.sections.filter((s) => isSidebarKind(s.kind)), right = r.sections.filter((s) => !isSidebarKind(s.kind));
    return (
      <div className={page} style={style}>
        <div className="cols">
          <div className={"left" + (t.useGradient ? " grad" : "")}>
            {photo && <div style={{ marginBottom: "1em" }}>{photo}</div>}
            <h1 style={{ fontSize: "1.5em" }}>{p.fullName || "Your name"}</h1>
            {p.headline && <div className="headline" style={{ marginBottom: ".8em" }}>{p.headline}</div>}
            {contact.length > 0 && <div className="contact" style={{ margin: "0 0 1.2em" }}>{contact.map((c, i) => <span key={i}>{c}</span>)}</div>}
            {left.map((s, i) => <SectionView key={i} s={s} />)}
          </div>
          <div className="right">{right.map((s, i) => <SectionView key={i} s={s} />)}</div>
        </div>
      </div>
    );
  }
  return (
    <div className={page} style={style}>
      {layout === "banner"
        ? <div className={"banner" + (t.useGradient ? " grad" : "")}>{photo}<div>{head}</div></div>
        : <header style={{ marginBottom: "1.3em", display: "flex", gap: "1em", alignItems: "center", justifyContent: layout === "classic" || layout === "elegant" ? "center" : "flex-start" }}>{photo}<div>{head}</div></header>}
      {r.sections.map((s, i) => <SectionView key={i} s={s} />)}
    </div>
  );
}

/** Shows a sheet scaled to fit the width of its container. Used for thumbnails and the editor preview. */
export function Scaled({ r, width, maxScale = 1 }: { r: Resume; width?: number; maxScale?: number }) {
  const box = useRef<HTMLDivElement>(null);
  const [k, setK] = useState(0.5);
  const pageW = r.theme.pageFormat === "a4" ? 793.7 : 816;
  useLayoutEffect(() => {
    const el = box.current; if (!el) return;
    const fit = () => setK(Math.min(maxScale, (width ?? el.clientWidth) / pageW));
    fit();
    const ro = new ResizeObserver(fit); ro.observe(el); return () => ro.disconnect();
  }, [pageW, width, maxScale]);
  return (
    <div ref={box} style={{ width: width ?? "100%", overflow: "hidden" }}>
      <div style={{ width: pageW, transform: `scale(${k})`, transformOrigin: "top left", height: (r.theme.pageFormat === "a4" ? 1122.5 : 1056) * k, pointerEvents: "none" }}>
        <ResumeSheet r={r} />
      </div>
    </div>
  );
}
