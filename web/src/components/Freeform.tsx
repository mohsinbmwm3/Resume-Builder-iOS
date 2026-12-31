import { useRef, type CSSProperties } from "react";
import type { Resume } from "../lib/types";

export type Block = { id: string; kind: "text" | "image"; text: string; imageData?: string | null; frame: [[number, number], [number, number]]; z: number; fontSize: number; isBold: boolean; isItalic: boolean; alignment: number; colorHex: string };

/** Page size in points, the unit the phone apps use for free-form layouts. */
export const pageSizePt = (r: Resume): [number, number] => (r.theme.pageFormat === "a4" ? [595.28, 841.89] : [612, 792]);
export const PX = 96 / 72;

const blockStyle = (b: Block): CSSProperties => ({
  position: "absolute", left: b.frame[0][0] * PX, top: b.frame[0][1] * PX, width: b.frame[1][0] * PX, height: b.frame[1][1] * PX, zIndex: Math.round(b.z)
});
const textStyle = (b: Block): CSSProperties => ({
  fontSize: b.fontSize * PX, fontWeight: b.isBold ? 700 : 400, fontStyle: b.isItalic ? "italic" : "normal", color: b.colorHex || "#000",
  textAlign: (["left", "center", "right"] as const)[b.alignment] ?? "left", whiteSpace: "pre-wrap", lineHeight: 1.25, overflow: "hidden", width: "100%", height: "100%", fontFamily: "Inter, Helvetica, Arial, sans-serif"
});
const blocksOf = (r: Resume): Block[] => (Array.isArray(r.blocks) ? (r.blocks as Block[]).filter((b) => b && Array.isArray(b.frame)) : []);

/** A free-form page as it prints. */
export function FreeformSheet({ r }: { r: Resume }) {
  const [w, h] = pageSizePt(r);
  return (
    <div className={"sheet ff" + (r.theme.pageFormat === "a4" ? " a4" : "")} style={{ width: w * PX, height: h * PX, minHeight: h * PX }}>
      {blocksOf(r).map((b) => (
        <div key={b.id} style={blockStyle(b)}>
          {b.kind === "image" ? (b.imageData ? <img alt="" src={`data:image/jpeg;base64,${b.imageData}`} style={{ width: "100%", height: "100%", objectFit: "cover" }} /> : null) : <div style={textStyle(b)}>{b.text}</div>}
        </div>
      ))}
    </div>
  );
}

/** The editable page: click to select, drag to move, pull the corner to resize, double-click text to type. */
export function FreeformCanvas({ r, scale, selected, onSelect, onChange }: {
  r: Resume; scale: number; selected: string | null; onSelect: (id: string | null) => void; onChange: (blocks: Block[]) => void;
}) {
  const [pw, ph] = pageSizePt(r);
  const blocks = blocksOf(r);
  const drag = useRef<{ id: string; mode: "move" | "size"; sx: number; sy: number; frame: Block["frame"] } | null>(null);
  const k = PX * scale;

  const start = (e: React.PointerEvent, b: Block, mode: "move" | "size") => {
    e.stopPropagation(); onSelect(b.id);
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
    drag.current = { id: b.id, mode, sx: e.clientX, sy: e.clientY, frame: JSON.parse(JSON.stringify(b.frame)) };
  };
  const move = (e: React.PointerEvent) => {
    const d = drag.current; if (!d) return;
    const dx = (e.clientX - d.sx) / k, dy = (e.clientY - d.sy) / k;
    const [[x, y], [w, h]] = d.frame;
    const next: Block["frame"] = d.mode === "move"
      ? [[clamp(x + dx, 0, pw - w), clamp(y + dy, 0, ph - h)], [w, h]]
      : [[x, y], [clamp(w + dx, 24, pw - x), clamp(h + dy, 12, ph - y)]];
    onChange(blocks.map((b) => (b.id === d.id ? { ...b, frame: next } : b)));
  };
  const end = () => { drag.current = null; };

  return (
    <div style={{ width: pw * PX * scale, height: ph * PX * scale }} onPointerMove={move} onPointerUp={end}>
      <div className={"sheet ff" + (r.theme.pageFormat === "a4" ? " a4" : "")} onPointerDown={() => onSelect(null)}
        style={{ width: pw * PX, height: ph * PX, minHeight: ph * PX, transform: `scale(${scale})`, transformOrigin: "top left" }}>
        {blocks.map((b) => {
          const on = b.id === selected;
          return (
            <div key={b.id} style={{ ...blockStyle(b), outline: on ? "2px solid var(--accent)" : "1px dashed transparent", cursor: "move", touchAction: "none" }}
              onPointerDown={(e) => start(e, b, "move")}>
              {b.kind === "image" ? (b.imageData ? <img draggable={false} alt="" src={`data:image/jpeg;base64,${b.imageData}`} style={{ width: "100%", height: "100%", objectFit: "cover", pointerEvents: "none" }} /> : null)
                : on ? <textarea value={b.text} autoFocus onPointerDown={(e) => e.stopPropagation()} onChange={(e) => onChange(blocks.map((x) => (x.id === b.id ? { ...x, text: e.target.value } : x)))}
                  style={{ ...textStyle(b), border: 0, background: "rgba(79,70,229,.06)", resize: "none", outline: "none", padding: 0 }} />
                : <div style={{ ...textStyle(b), pointerEvents: "none" }}>{b.text || <span style={{ color: "#aaa" }}>Empty text</span>}</div>}
              {on && <div onPointerDown={(e) => start(e, b, "size")} style={{ position: "absolute", right: -6, bottom: -6, width: 14, height: 14, borderRadius: 4, background: "var(--accent)", cursor: "nwse-resize", border: "2px solid #fff" }} />}
            </div>
          );
        })}
      </div>
    </div>
  );
}
const clamp = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), Math.max(lo, hi));

// MARK: Side panel for a free-form resume
import { Seg } from "./ui";
import { Icon } from "./Icon";
import { photoToBase64, uuid } from "../lib/util";

export function FreeformPanel({ r, sel, setSel, setBlocks, setPage }: { r: Resume; sel: string | null; setSel: (id: string | null) => void; setBlocks: (b: Block[]) => void; setPage: (f: string) => void }) {
  const blocks = blocksOf(r);
  const cur = blocks.find((b) => b.id === sel) ?? null;
  const top = blocks.reduce((m, b) => Math.max(m, b.z), 0);
  const patch = (fn: (b: Block) => Block) => setBlocks(blocks.map((b) => (b.id === sel ? fn(b) : b)));
  const add = (kind: "text" | "image", imageData?: string) => {
    const b: Block = { id: uuid(), kind, text: kind === "text" ? "New text" : "", imageData: imageData ?? null, frame: kind === "text" ? [[48, 48 + blocks.length * 6], [260, 28]] : [[48, 48], [140, 140]], z: top + 1, fontSize: 14, isBold: false, isItalic: false, alignment: 0, colorHex: "#000000" };
    setBlocks([...blocks, b]); setSel(b.id);
  };
  return (
    <>
      <div className="card pad stack">
        <h3>Free-form page</h3>
        <p className="muted small">Place text and pictures anywhere. Click a block to select it, drag to move, pull the corner to resize.</p>
        <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
          <button className="btn soft sm" onClick={() => add("text")}><Icon name="plus" size={15} />Text</button>
          <label className="btn soft sm" style={{ cursor: "pointer" }}><Icon name="plus" size={15} />Picture
            <input type="file" accept="image/*" hidden onChange={async (e) => { const f = e.target.files?.[0]; e.target.value = ""; if (f) { try { add("image", await photoToBase64(f)); } catch { /* ignore */ } } }} /></label>
        </div>
        <Seg value={r.theme.pageFormat} onChange={setPage} options={[{ id: "usLetter", label: "US Letter" }, { id: "a4", label: "A4" }]} />
      </div>
      {cur ? (
        <div className="card pad stack">
          <h3>{cur.kind === "text" ? "Text block" : "Picture"}</h3>
          {cur.kind === "text" && <>
            <div className="row"><label className="field"><span>Size</span><input className="input" type="number" min={6} max={96} value={cur.fontSize} onChange={(e) => patch((b) => ({ ...b, fontSize: Number(e.target.value) || 14 }))} /></label>
              <label className="field"><span>Colour</span><input type="color" value={/^#[0-9a-f]{6}$/i.test(cur.colorHex) ? cur.colorHex : "#000000"} onChange={(e) => patch((b) => ({ ...b, colorHex: e.target.value }))} style={{ width: "100%", height: 40, border: 0, background: "none" }} /></label></div>
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              <button className={"btn sm " + (cur.isBold ? "" : "ghost")} onClick={() => patch((b) => ({ ...b, isBold: !b.isBold }))}><b>B</b></button>
              <button className={"btn sm " + (cur.isItalic ? "" : "ghost")} onClick={() => patch((b) => ({ ...b, isItalic: !b.isItalic }))}><i>I</i></button>
              <Seg value={String(cur.alignment)} onChange={(v) => patch((b) => ({ ...b, alignment: Number(v) }))} options={[{ id: "0", label: "Left" }, { id: "1", label: "Centre" }, { id: "2", label: "Right" }]} />
            </div></>}
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <button className="btn ghost sm" onClick={() => patch((b) => ({ ...b, z: top + 1 }))}>Bring to front</button>
            <button className="btn ghost sm" onClick={() => patch((b) => ({ ...b, z: Math.min(...blocks.map((x) => x.z)) - 1 }))}>Send to back</button>
            <button className="btn danger sm" onClick={() => { setBlocks(blocks.filter((b) => b.id !== cur.id)); setSel(null); }}><Icon name="trash" size={15} />Delete</button>
          </div>
        </div>
      ) : <p className="muted small" style={{ padding: "0 4px" }}>{blocks.length ? "Select a block to change it." : "This page is empty. Add some text to begin."}</p>}
    </>
  );
}
