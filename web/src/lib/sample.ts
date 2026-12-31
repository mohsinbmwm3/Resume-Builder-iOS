import type { Resume } from "./types";
import { isoNow, uuid } from "./util";

const d = (y: number, m: number) => `${y}-${String(m).padStart(2, "0")}-01T00:00:00Z`;

export function sampleResume(): Resume {
  const item = (headline: string, sub: string, s: string | null, e: string | null, loc: string, bullets: string[]) =>
    ({ headline, subheadline: sub, startDate: s, endDate: e, location: loc, bullets, uid: uuid() });
  return {
    id: uuid(), title: "Sample: product designer", updatedAt: isoNow(), layoutMode: "structured", blocks: [], photo: null,
    person: { fullName: "Jordan Rivera", headline: "Senior product designer", email: "jordan@example.com", phone: "+1 (555) 010-2030", location: "Austin, TX", links: [{ id: uuid(), label: "Portfolio", url: "jordanrivera.design" }] },
    theme: { template: "modern", accentHex: "#4F46E5", bodySize: 11, marginPt: 48, spacingScale: 1, pageFormat: "usLetter", useGradient: true },
    sections: [
      { kind: "summary", title: "Summary", isVisible: true, uid: uuid(), items: [item("Summary", "", null, null, "", [])].map((i) => ({ ...i, headline: "", subheadline: "", bullets: ["Product designer with 8 years of experience shipping mobile and web products used by millions. Leads research, design systems and cross-functional delivery."] })) },
      { kind: "experience", title: "Experience", isVisible: true, uid: uuid(), items: [
        item("Northwind", "Senior product designer", d(2021, 3), null, "Remote", ["Led the redesign of onboarding, lifting week-one activation from 41% to 58%.", "Built a shared design system used by 6 product teams and 40 designers and engineers.", "Ran 30+ customer interviews a year and turned findings into a clear roadmap."]),
        item("Brightside Labs", "Product designer", d(2017, 6), d(2021, 2), "Austin, TX", ["Shipped a mobile checkout that cut drop-off by a quarter.", "Introduced weekly design critiques that shortened review cycles by two days."])
      ] },
      { kind: "education", title: "Education", isVisible: true, uid: uuid(), items: [item("University of Texas at Austin", "BA, Human-centered design", d(2012, 9), d(2016, 5), "Austin, TX", [])] },
      { kind: "skills", title: "Skills", isVisible: true, uid: uuid(), items: [
        item("Design", "", null, null, "", ["Interaction design", "Prototyping", "Design systems", "User research"]),
        item("Tools", "", null, null, "", ["Figma", "Framer", "SwiftUI basics", "SQL"])
      ] }
    ]
  };
}
