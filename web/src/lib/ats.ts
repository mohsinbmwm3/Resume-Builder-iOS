// A simple, honest keyword match: which words a job post leans on, and which of them your resume already says.
const STOP = new Set(("a about above after again all also am an and any are as at be because been before being below between both but by can could did do does doing down during each few for from further had has have having he her here hers him his how i if in into is it its just me more most my no nor not now of off on once only or other our out over own same she should so some such than that the their them then there these they this those through to too under until up us very was we were what when where which while who whom why will with would you your " +
  "ability able across all are including must experience work working strong years year team teams role job position company looking required requirements preferred plus etc will within well using use new join make help build great good").split(" "));

const tokens = (text: string): string[] => text.toLowerCase().replace(/[^a-z0-9+#.\s/-]/g, " ").split(/\s+/).map((t) => t.replace(/^[.\-/]+|[.\-/]+$/g, "")).filter(Boolean);

export interface KeywordResult { keyword: string; found: boolean; weight: number }

export function jobKeywords(jd: string, limit = 24): { keyword: string; weight: number }[] {
  const toks = tokens(jd);
  const counts = new Map<string, number>();
  const bump = (w: string, n: number) => counts.set(w, (counts.get(w) ?? 0) + n);
  toks.forEach((t, i) => {
    if (t.length < 2 || STOP.has(t) || /^\d+$/.test(t)) return;
    bump(t, 1);
    const nx = toks[i + 1];
    if (nx && !STOP.has(nx) && nx.length > 1 && !/^\d+$/.test(nx)) bump(`${t} ${nx}`, 1.4);
  });
  // A two-word phrase only counts if it repeats; single words win otherwise.
  return [...counts.entries()]
    .filter(([w, n]) => !w.includes(" ") || n >= 2.8)
    .map(([keyword, n]) => ({ keyword, weight: n }))
    .sort((a, b) => b.weight - a.weight || a.keyword.localeCompare(b.keyword))
    .slice(0, limit);
}

export function coverage(jd: string, resume: string): { score: number; results: KeywordResult[] } {
  const keys = jobKeywords(jd);
  const hay = " " + tokens(resume).join(" ") + " ";
  const results = keys.map((k) => ({ ...k, found: hay.includes(" " + k.keyword + " ") || hay.includes(" " + k.keyword) && k.keyword.length > 4 }));
  const total = results.reduce((s, r) => s + r.weight, 0);
  const got = results.filter((r) => r.found).reduce((s, r) => s + r.weight, 0);
  return { score: total ? Math.round((got / total) * 100) : 0, results };
}
