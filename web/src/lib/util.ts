import type { Doc, Item, Person, Resume, Section, Theme } from "./types";

export const uuid = (): string => crypto.randomUUID().toUpperCase();
/** Same format the apps write: ISO 8601 with whole seconds. */
export const isoNow = (): string => new Date().toISOString().replace(/\.\d{3}Z$/, "Z");
export const isoOf = (ms: number): string => new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");
export const msOf = (iso: string | undefined | null): number => { const t = iso ? Date.parse(iso) : NaN; return Number.isFinite(t) ? t : 0; };

export const blankPerson = (): Person => ({ fullName: "", headline: "", email: "", phone: "", location: "", links: [] });
export const blankTheme = (): Theme => ({ template: "modern", accentHex: "#4F46E5", bodySize: 11, marginPt: 48, spacingScale: 1, pageFormat: "usLetter", useGradient: true });
export const blankItem = (): Item => ({ headline: "", subheadline: "", startDate: null, endDate: null, location: "", bullets: [], uid: uuid() });
export const blankSection = (kind: string, title: string): Section => ({ kind, title, isVisible: true, items: [blankItem()], uid: uuid() });

export function newResume(title = "Untitled resume"): Resume {
  return {
    id: uuid(), title, updatedAt: isoNow(), person: blankPerson(),
    sections: [blankSection("summary", "Summary"), blankSection("experience", "Experience"), blankSection("education", "Education"), blankSection("skills", "Skills")],
    theme: blankTheme(), layoutMode: "structured", blocks: [], photo: null
  };
}

export function formatMonth(iso: string | null | undefined): string {
  if (!iso) return "";
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? "" : d.toLocaleDateString("en-US", { month: "short", year: "numeric", timeZone: "UTC" });
}
export const dateRange = (it: Item): string => {
  if (!it.startDate && !it.endDate) return "";
  return `${formatMonth(it.startDate) || ""}${it.startDate ? " to " : ""}${it.endDate ? formatMonth(it.endDate) : "Present"}`;
};
export const relativeTime = (ms: number): string => {
  const s = Math.round((Date.now() - ms) / 1000);
  if (s < 45) return "just now";
  if (s < 3600) return `${Math.round(s / 60)} min ago`;
  if (s < 86400) return `${Math.round(s / 3600)} h ago`;
  return new Date(ms).toLocaleDateString("en-US", { month: "short", day: "numeric" });
};

export const clone = <T,>(x: T): T => JSON.parse(JSON.stringify(x));

export function resumeText(r: Resume): string {
  const parts: string[] = [r.person.fullName, r.person.headline, r.person.location];
  for (const s of r.sections) {
    if (!s.isVisible) continue;
    parts.push(s.title);
    for (const i of s.items) parts.push(i.headline, i.subheadline ?? "", i.location ?? "", ...i.bullets);
  }
  return parts.filter(Boolean).join("\n");
}

export const isDoc = (x: unknown): x is Doc => !!x && typeof x === "object" && typeof (x as Doc).id === "string";

export function downloadText(name: string, text: string, mime = "application/json") {
  const url = URL.createObjectURL(new Blob([text], { type: mime }));
  const a = document.createElement("a"); a.href = url; a.download = name; a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

/** Resizes a picked photo to at most 480 px and returns base64 JPEG, small enough to sync. */
export function photoToBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    const url = URL.createObjectURL(file);
    img.onload = () => {
      const max = 480, k = Math.min(1, max / Math.max(img.width, img.height));
      const c = document.createElement("canvas"); c.width = Math.round(img.width * k); c.height = Math.round(img.height * k);
      c.getContext("2d")!.drawImage(img, 0, 0, c.width, c.height);
      URL.revokeObjectURL(url);
      resolve(c.toDataURL("image/jpeg", 0.85).split(",")[1]);
    };
    img.onerror = () => { URL.revokeObjectURL(url); reject(new Error("That file isn't a picture we can read.")); };
    img.src = url;
  });
}
