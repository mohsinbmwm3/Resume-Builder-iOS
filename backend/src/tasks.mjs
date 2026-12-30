// Server side prompts for the AI assistant. Keeping them here means every app (iPhone, Android)
// gets the same behaviour and the prompts can be improved without shipping an app update.

const RULES = [
  "You help people write resumes and job applications.",
  "Use only facts that appear in the text or context you are given.",
  "Never invent employers, job titles, dates, numbers, tools, degrees or results.",
  "If a detail is missing, leave it out instead of guessing.",
  "Write plain text only. No markdown, no quotation marks around the answer, no preamble."
].join(" ");

const BULLET_RULES = "Write each bullet on its own line. Start with a strong past tense verb (present tense for a current role). Keep each bullet under 25 words. Do not number the lines or add bullet symbols.";

const lim = (s, n) => (typeof s === "string" ? s.trim().slice(0, n) : "");

/** Each task: what it needs, and how to build the prompt. `lines` means the answer is split into one item per line. */
export const TASKS = {
  improve: { needs: "text", lines: false, ask: (i) => `Improve the wording of this text. Keep the meaning and every fact.\n\nText:\n${i.text}` },
  shorter: { needs: "text", lines: false, ask: (i) => `Make this text shorter. Keep the most important facts.\n\nText:\n${i.text}` },
  impact: { needs: "text", lines: false, ask: (i) => `Rewrite this to show impact more clearly. Do not add numbers or results that are not already in the text.\n\nText:\n${i.text}` },
  fix_grammar: { needs: "text", lines: false, ask: (i) => `Fix spelling and grammar only. Do not change the meaning or style.\n\nText:\n${i.text}` },
  expand: { needs: "text", lines: false, ask: (i) => `Expand this into a fuller version using only what it says and the context.\n\nText:\n${i.text}` },
  headline: { needs: "context", lines: false, ask: (i) => `Write a professional headline of at most 8 words for this person.\n\nContext:\n${i.context}\n\nCurrent headline: ${i.text || "none"}` },
  summary: { needs: "context", lines: false, ask: (i) => `Write a professional summary of 2 to 4 sentences for the top of a resume.${i.tone ? ` Tone: ${i.tone}.` : ""}\n\nContext:\n${i.context}${i.text ? `\n\nCurrent summary:\n${i.text}` : ""}` },
  bullets_from_speech: { needs: "text", lines: true, bullets: true, ask: (i) => `This is a spoken description of work. Turn it into resume bullets. ${BULLET_RULES}\n\n${i.context ? `Context:\n${i.context}\n\n` : ""}Transcript:\n${i.text}` },
  journal_entry: { needs: "text", lines: true, bullets: true, ask: (i) => `Turn this note about something the person achieved into one resume bullet, or two if it clearly has two separate results. ${BULLET_RULES}\n\n${i.context ? `Context:\n${i.context}\n\n` : ""}Note:\n${i.text}` },
  tailor_bullet: { needs: "text", needsJob: true, lines: false, ask: (i) => `Rewrite this bullet so it uses wording from the job description, but only where it is true to the bullet. Do not add skills, tools or results the bullet does not mention. If nothing fits, return the bullet unchanged.\n\nBullet:\n${i.text}\n\nJob description:\n${i.jobDescription}` },
  job_keywords: { needs: "jobDescription", lines: true, ask: (i) => `List the 15 most important skills, tools and requirements in this job description. One per line, 1 to 3 words each, no numbering.\n\nJob description:\n${i.jobDescription}` },
  cover_letter: { needs: "jobDescription", lines: false, ask: (i) => `Write a cover letter of 3 short paragraphs for this job, using only the candidate details below. Do not invent experience. End with a short sign-off using the candidate's name if given.${i.tone ? ` Tone: ${i.tone}.` : ""}\n\nCandidate details:\n${i.context}\n\nJob description:\n${i.jobDescription}` }
};

export function validateTask(body) {
  if (!body || typeof body !== "object") return { ok: false, error: "Body must be JSON." };
  const task = TASKS[body.task];
  if (!task) return { ok: false, error: "Unknown task." };
  const input = {
    text: lim(body.text, 4000),
    context: lim(body.context, 5000),
    jobDescription: lim(body.jobDescription, 6000),
    tone: lim(body.tone, 40)
  };
  if (!input[task.needs]) return { ok: false, error: `${task.needs} is required for this task.` };
  if (task.needsJob && !input.jobDescription) return { ok: false, error: "jobDescription is required for this task." };
  return { ok: true, task, input };
}

export function buildTaskPrompt(task, input) {
  return { instructions: RULES, prompt: task.ask(input) };
}

/** Splits a model answer into clean lines. Removes bullet symbols, numbering and blank lines. */
export function toLines(text, { bullets = false } = {}) {
  return text.split(/\r?\n/)
    .map((l) => l.replace(/^\s*(?:[-*•·]|\d+[.)])\s+/, "").replace(/^["“]|["”]$/g, "").trim())
    .filter(Boolean)
    .slice(0, bullets ? 6 : 30);
}

/** Removes markdown the model may add even when told not to. */
export function plain(text) {
  return text.replace(/\*\*(.*?)\*\*/g, "$1").replace(/^#+\s*/gm, "").replace(/^["“](.*)["”]$/s, "$1").trim();
}
