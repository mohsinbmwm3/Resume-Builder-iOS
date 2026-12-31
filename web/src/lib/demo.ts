import { store } from "./store";
import { sampleResume } from "./sample";
import { isoNow, uuid } from "./util";

/** Fills an empty browser with example data. Only used for preview builds (VITE_DEMO=1). */
export function seedDemo() {
  if (["resume", "application", "careerItem"].some((c) => store.count(c as any) > 0)) return;
  const modern = sampleResume(); modern.title = "Product designer";
  const side = { ...sampleResume(), id: uuid(), title: "Design lead", theme: { ...modern.theme, template: "sidebar", accentHex: "#0EA5E9" } };
  const banner = { ...sampleResume(), id: uuid(), title: "Portfolio version", theme: { ...modern.theme, template: "banner", accentHex: "#7C3AED" } };
  const classic = { ...sampleResume(), id: uuid(), title: "Classic, one page", theme: { ...modern.theme, template: "classic", accentHex: "#111827" } };
  [classic, banner, side, modern].forEach((r) => store.put("resume", r));
  const app = (company: string, role: string, statusRaw: string, location: string, salary: string) =>
    store.put("application", { id: uuid(), company, role, statusRaw, location, salary, appliedDate: statusRaw === "wishlist" ? null : isoNow(), jobURL: "", notes: "", jobDescription: "", resumeID: null, resumeTitle: "", rounds: [], createdAt: isoNow(), updatedAt: isoNow() });
  app("Figma", "Staff product designer", "interviewing", "Remote", "$210k");
  app("Linear", "Product designer", "applied", "Remote", "");
  app("Stripe", "Senior designer, payments", "applied", "Seattle, WA", "$195k");
  app("Notion", "Design systems lead", "wishlist", "New York, NY", "");
  app("Airbnb", "Principal designer", "offer", "San Francisco, CA", "$230k");
  app("Acme Corp", "Product designer", "rejected", "Austin, TX", "");
  const item = { id: uuid(), kindRaw: "job", organization: "Northwind", title: "Senior product designer", location: "Remote", startDate: "2021-03-01T00:00:00Z", endDate: null, createdAt: isoNow(), updatedAt: isoNow() };
  store.put("careerItem", item);
  ["Led the redesign of onboarding, lifting week-one activation from 41% to 58%.", "Built a shared design system used by 6 product teams."]
    .forEach((text) => store.put("achievement", { id: uuid(), text, tags: [], itemID: item.id, sourceRaw: "manual", isPinned: false, createdAt: isoNow(), updatedAt: isoNow() }));
  ["Figma", "Prototyping", "User research", "Design systems", "SQL"].forEach((name) => store.put("careerSkill", { id: uuid(), name, group: "Skills", updatedAt: isoNow() }));
  store.put("careerProfile", { id: uuid(), person: { fullName: "Jordan Rivera", headline: "Senior product designer", email: "jordan@example.com", phone: "+1 (555) 010-2030", location: "Austin, TX", links: [] }, summary: "Product designer with 8 years of experience shipping mobile and web products.", createdAt: isoNow(), updatedAt: isoNow() });
}
