import { useEffect, useRef, useState, useSyncExternalStore, type ReactNode } from "react";
import { Icon } from "./Icon";

// MARK: Toasts
type Toast = { id: number; text: string; error: boolean };
let toasts: Toast[] = [];
const tl = new Set<() => void>();
export function toast(text: string, error = false) {
  const t = { id: Date.now() + Math.random(), text, error };
  toasts = [...toasts, t]; tl.forEach((l) => l());
  setTimeout(() => { toasts = toasts.filter((x) => x.id !== t.id); tl.forEach((l) => l()); }, error ? 5200 : 2800);
}
export function Toasts() {
  const list = useSyncExternalStore((l) => { tl.add(l); return () => { tl.delete(l); }; }, () => toasts);
  return <div className="toasts" role="status" aria-live="polite">{list.map((t) => <div key={t.id} className={"toast" + (t.error ? " error" : "")}>{t.text}</div>)}</div>;
}

// MARK: Modal
export function Modal({ children, onClose, wide }: { children: ReactNode; onClose: () => void; wide?: boolean }) {
  useEffect(() => {
    const h = (e: KeyboardEvent) => { if (e.key === "Escape") onClose(); };
    window.addEventListener("keydown", h); return () => window.removeEventListener("keydown", h);
  }, [onClose]);
  return <div className="scrim" onMouseDown={(e) => { if (e.target === e.currentTarget) onClose(); }}><div className={"modal" + (wide ? " wide" : "")} role="dialog" aria-modal>{children}</div></div>;
}

export function Drawer({ children, onClose }: { children: ReactNode; onClose: () => void }) {
  useEffect(() => { const h = (e: KeyboardEvent) => { if (e.key === "Escape") onClose(); }; window.addEventListener("keydown", h); return () => window.removeEventListener("keydown", h); }, [onClose]);
  return <><div className="scrim" style={{ justifyItems: "end" }} onMouseDown={onClose} /><aside className="drawer" role="dialog">{children}</aside></>;
}

// MARK: Menu
export function Menu({ items, label = "More" }: { items: ({ label: string; onClick: () => void; danger?: boolean; icon?: string } | null)[]; label?: string }) {
  const [open, setOpen] = useState(false);
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!open) return;
    const h = (e: MouseEvent) => { if (!ref.current?.contains(e.target as Node)) setOpen(false); };
    document.addEventListener("mousedown", h); return () => document.removeEventListener("mousedown", h);
  }, [open]);
  return (
    <div ref={ref} style={{ position: "relative", display: "inline-block" }} onClick={(e) => e.stopPropagation()}>
      <button className="iconbtn more" aria-label={label} onClick={() => setOpen(!open)}><Icon name="more" /></button>
      {open && <div className="menu" style={{ right: 0, top: "100%" }}>
        {items.map((it, i) => it === null ? <hr key={i} /> :
          <button key={i} className={it.danger ? "dangerous" : ""} onClick={() => { setOpen(false); it.onClick(); }}>{it.icon && <Icon name={it.icon} size={17} />}{it.label}</button>)}
      </div>}
    </div>
  );
}

// MARK: Fields
export function Field({ label, value, onChange, placeholder, type = "text", multiline, rows, trailing }: {
  label: string; value: string; onChange: (v: string) => void; placeholder?: string; type?: string; multiline?: boolean; rows?: number; trailing?: ReactNode;
}) {
  return (
    <label className="field">
      <span style={{ display: "flex", alignItems: "center", gap: 8 }}>{label}<span style={{ marginLeft: "auto" }}>{trailing}</span></span>
      {multiline
        ? <textarea className="textarea" rows={rows ?? 4} value={value} placeholder={placeholder} onChange={(e) => onChange(e.target.value)} />
        : <input className="input" type={type} value={value} placeholder={placeholder} onChange={(e) => onChange(e.target.value)} />}
    </label>
  );
}

export function Seg<T extends string>({ value, options, onChange }: { value: T; options: { id: T; label: string }[]; onChange: (v: T) => void }) {
  return <div className="seg" role="tablist">{options.map((o) => <button key={o.id} className={o.id === value ? "on" : ""} onClick={() => onChange(o.id)}>{o.label}</button>)}</div>;
}

export function Empty({ icon, title, text, action }: { icon: string; title: string; text: string; action?: ReactNode }) {
  return <div className="empty"><div className="big"><Icon name={icon} size={30} /></div><h2>{title}</h2><p style={{ maxWidth: 420, margin: "0 auto 18px" }}>{text}</p>{action}</div>;
}

export function PageHead({ title, sub, children }: { title: string; sub?: string; children?: ReactNode }) {
  return <div className="page-head"><div className="grow"><h1>{title}</h1>{sub && <div className="sub">{sub}</div>}</div>{children}</div>;
}

export function Confirm({ title, text, action, onYes, onClose }: { title: string; text: string; action: string; onYes: () => void; onClose: () => void }) {
  return <Modal onClose={onClose}><h2>{title}</h2><p className="muted" style={{ margin: "6px 0 22px" }}>{text}</p>
    <div style={{ display: "flex", gap: 10, justifyContent: "flex-end" }}><button className="btn ghost" onClick={onClose}>Cancel</button><button className="btn danger" onClick={() => { onYes(); onClose(); }}>{action}</button></div></Modal>;
}

// MARK: Drag and drop reordering (native, no library)
export function useSortable<T>(items: T[], onReorder: (next: T[]) => void, group: string) {
  const [from, setFrom] = useState<number | null>(null);
  const [over, setOver] = useState<number | null>(null);
  return {
    over,
    props: (i: number) => ({
      onDragOver: (e: React.DragEvent) => { if (from !== null && e.dataTransfer.types.includes("text/x-" + group)) { e.preventDefault(); e.stopPropagation(); setOver(i); } },
      onDragLeave: () => setOver((o) => (o === i ? null : o)),
      onDrop: (e: React.DragEvent) => {
        if (from === null) return;
        e.preventDefault(); e.stopPropagation();
        if (from !== i) { const next = items.slice(); const [m] = next.splice(from, 1); next.splice(i, 0, m); onReorder(next); }
        setFrom(null); setOver(null);
      }
    }),
    grip: (i: number) => ({
      draggable: true,
      onDragStart: (e: React.DragEvent) => { e.dataTransfer.setData("text/x-" + group, String(i)); e.dataTransfer.effectAllowed = "move"; const row = (e.currentTarget as HTMLElement).closest("[data-drag-row]"); if (row) e.dataTransfer.setDragImage(row, 12, 12); setFrom(i); },
      onDragEnd: () => { setFrom(null); setOver(null); }
    })
  };
}
