import { store } from "./store";
import type { Resume } from "./types";
import { blankItem, blankSection, isoNow, newResume, uuid } from "./util";
import { jobKeywords } from "./ats";

/** Builds a resume from the career profile. Nothing is invented: it only uses what was saved. With a job description, achievements that share more words with it come first. */
export function resumeFromCareer(jd: string): Resume {
  const r = newResume("Resume from career");
  const profile = store.list<any>("careerProfile")[0];
  if (profile) r.person = { ...r.person, ...profile.person, links: profile.person?.links ?? [] };
  const items = store.list<any>("careerItem"), ach = store.list<any>("achievement"), skills = store.list<any>("careerSkill");
  const keys = jd.trim() ? jobKeywords(jd, 40).map((k) => k.keyword) : [];
  const score = (t: string) => { const l = t.toLowerCase(); return keys.reduce((n, k) => n + (l.includes(k) ? 1 : 0), 0) + (0); };
  const byStart = (a: any, b: any) => (b.startDate ?? "").localeCompare(a.startDate ?? "");
  const bullets = (id: string, max: number) => ach.filter((a) => (a.itemID ?? "").toUpperCase() === id.toUpperCase() && String(a.text).trim())
    .sort((a, b) => (b.isPinned ? 1 : 0) - (a.isPinned ? 1 : 0) || score(b.text) - score(a.text)).slice(0, max).map((a) => String(a.text).trim());
  const build = (kind: string, title: string, kinds: string[], max: number) => {
    const list = items.filter((i) => kinds.includes(i.kindRaw)).sort(byStart);
    if (!list.length) return null;
    const sec = blankSection(kind, title); sec.items = list.map((i) => ({ ...blankItem(), headline: i.organization || i.title, subheadline: i.organization ? i.title : "", startDate: i.startDate ?? null, endDate: i.endDate ?? null, location: i.location ?? "", bullets: bullets(i.id, max), uid: uuid() }));
    return sec;
  };
  const sections = [
    profile?.summary ? Object.assign(blankSection("summary", "Summary"), { items: [{ ...blankItem(), headline: profile.summary }] }) : null,
    build("experience", "Experience", ["job"], 4), build("projects", "Projects", ["project"], 3),
    build("education", "Education", ["education", "certification"], 2)
  ].filter(Boolean) as Resume["sections"];
  if (skills.length) {
    const groups = new Map<string, string[]>();
    skills.forEach((s) => groups.set(s.group || "Skills", [...(groups.get(s.group || "Skills") ?? []), s.name]));
    const sec = blankSection("skills", "Skills");
    sec.items = [...groups.entries()].map(([g, names]) => ({ ...blankItem(), headline: g, bullets: names.sort((a, b) => score(b) - score(a)) }));
    sections.push(sec);
  }
  if (sections.length) r.sections = sections;
  r.updatedAt = isoNow();
  return r;
}
