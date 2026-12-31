// Documents are kept as plain JSON in the same shape the phone apps use, so sync round-trips and unknown fields survive.
export type Collection = "resume" | "coverLetter" | "application" | "careerProfile" | "careerItem" | "achievement" | "careerSkill";
export const COLLECTIONS: Collection[] = ["resume", "coverLetter", "application", "careerProfile", "careerItem", "achievement", "careerSkill"];

export type Doc = { id: string; updatedAt: string; [k: string]: any };

export interface LinkItem { id: string; label: string; url: string }
export interface Person { fullName: string; headline: string; email: string; phone: string; location: string; links: LinkItem[] }
export interface Item { headline: string; subheadline?: string | null; startDate?: string | null; endDate?: string | null; location?: string | null; bullets: string[]; uid?: string }
export interface Section { kind: string; title: string; isVisible: boolean; items: Item[]; uid?: string }
export interface Theme { template: string; accentHex: string; bodySize: number; marginPt: number; spacingScale: number; pageFormat: string; useGradient: boolean }
export interface Resume extends Doc { title: string; person: Person; sections: Section[]; theme: Theme; layoutMode: string; blocks: any[]; photo?: string | null }

export const SECTION_KINDS: Record<string, { title: string; headline: string; sub: string; noun: string; dates: boolean; location: boolean; bullets: string }> = {
  summary: { title: "Summary", headline: "Summary", sub: "Subtitle (optional)", noun: "paragraph", dates: false, location: false, bullets: "Highlights" },
  experience: { title: "Experience", headline: "Company", sub: "Job title", noun: "position", dates: true, location: true, bullets: "Highlights" },
  education: { title: "Education", headline: "School", sub: "Degree or field of study", noun: "school", dates: true, location: true, bullets: "Highlights" },
  skills: { title: "Skills", headline: "Skill category", sub: "Note (optional)", noun: "skill group", dates: false, location: false, bullets: "Skills" },
  projects: { title: "Projects", headline: "Project name", sub: "Role or tech stack", noun: "project", dates: true, location: false, bullets: "Highlights" },
  achievements: { title: "Achievements", headline: "Achievement", sub: "Context (optional)", noun: "achievement", dates: false, location: false, bullets: "Highlights" },
  custom: { title: "Custom", headline: "Title", sub: "Subtitle (optional)", noun: "item", dates: false, location: false, bullets: "Highlights" }
};

export const APPLICATION_STATUSES = [
  { raw: "wishlist", label: "Wishlist", color: "#64748b" },
  { raw: "applied", label: "Applied", color: "#4F46E5" },
  { raw: "interviewing", label: "Interviewing", color: "#d97706" },
  { raw: "offer", label: "Offer", color: "#16a34a" },
  { raw: "rejected", label: "Rejected", color: "#dc2626" },
  { raw: "withdrawn", label: "Withdrawn", color: "#94a3b8" }
];

export const TEMPLATES = [
  { id: "modern", name: "Modern" }, { id: "banner", name: "Banner" }, { id: "sidebar", name: "Sidebar" },
  { id: "classic", name: "Classic" }, { id: "compact", name: "Compact" }, { id: "elegant", name: "Elegant" }
];
