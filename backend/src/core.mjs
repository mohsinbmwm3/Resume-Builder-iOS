import { createHmac, timingSafeEqual } from "node:crypto";

const UUID = /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;

export const MAX_INSTRUCTIONS = 2000;
export const MAX_PROMPT = 9000;

export function isValidDeviceId(id) {
  return typeof id === "string" && UUID.test(id);
}

/** Token = base64url(deviceId.issuedAtSeconds).signature. Stateless, so no database read to check it. */
export function signToken(deviceId, secret, nowSeconds) {
  const payload = Buffer.from(`${deviceId}.${nowSeconds}`).toString("base64url");
  const sig = createHmac("sha256", secret).update(payload).digest("base64url");
  return `${payload}.${sig}`;
}

/** Returns the device id when the token is genuine and not older than maxAgeDays, else null. */
export function verifyToken(token, secret, nowSeconds, maxAgeDays = 365) {
  if (typeof token !== "string") return null;
  const parts = token.split(".");
  if (parts.length !== 2) return null;
  const [payload, sig] = parts;
  const expected = createHmac("sha256", secret).update(payload).digest("base64url");
  const a = Buffer.from(sig);
  const b = Buffer.from(expected);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;

  const [deviceId, issued] = Buffer.from(payload, "base64url").toString().split(".");
  const issuedAt = Number(issued);
  if (!isValidDeviceId(deviceId) || !Number.isFinite(issuedAt)) return null;
  if (nowSeconds - issuedAt > maxAgeDays * 86400 || issuedAt > nowSeconds + 300) return null;
  return deviceId;
}

const KNOWN = {
  gemini: {
    url: "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions",
    model: "gemini-3.5-flash-lite", keyVar: "GEMINI_API_KEY", daily: 1000
  },
  groq: {
    url: "https://api.groq.com/openai/v1/chat/completions",
    model: "openai/gpt-oss-120b", keyVar: "GROQ_API_KEY", daily: 1000
  },
  openrouter: {
    url: "https://openrouter.ai/api/v1/chat/completions",
    model: "openrouter/free", keyVar: "OPENROUTER_API_KEY", daily: 150
  },
  // Paid. Only used when you add a key, so it works as a last-resort backup.
  openai: {
    url: "https://api.openai.com/v1/chat/completions",
    model: "gpt-4o-mini", keyVar: "OPENAI_API_KEY", daily: 300
  }
};

/**
 * Builds the ordered provider list from environment variables.
 * A provider is on when its key variable is set (GEMINI_API_KEY, GROQ_API_KEY, OPENROUTER_API_KEY,
 * OPENAI_API_KEY). Order comes from PROVIDER_ORDER (default: gemini,groq,openrouter,openai).
 * Optional per provider: <NAME>_MODEL, <NAME>_URL, <NAME>_DAILY (soft daily call budget).
 * The older UPSTREAM_URL/UPSTREAM_KEY/UPSTREAM_MODEL variables still work as a single provider.
 */
export function buildProviders(env) {
  const order = (env.PROVIDER_ORDER ?? "gemini,groq,openrouter,openai")
    .split(",").map((s) => s.trim().toLowerCase()).filter(Boolean);
  const list = [];
  for (const name of order) {
    const known = KNOWN[name];
    if (!known) continue;
    const key = env[known.keyVar];
    if (!key) continue;
    const up = name.toUpperCase();
    list.push({
      name, key,
      url: env[`${up}_URL`] || known.url,
      model: env[`${up}_MODEL`] || known.model,
      dailyLimit: Number(env[`${up}_DAILY`] ?? known.daily)
    });
  }
  if (list.length === 0 && env.UPSTREAM_KEY && env.UPSTREAM_URL) {
    list.push({
      name: "default", key: env.UPSTREAM_KEY, url: env.UPSTREAM_URL,
      model: env.UPSTREAM_MODEL, dailyLimit: Number(env.UPSTREAM_DAILY ?? 1000)
    });
  }
  return list;
}

export function dayKey(nowSeconds) {
  return new Date(nowSeconds * 1000).toISOString().slice(0, 10);
}

/** Checks the chat body. Returns { ok, value } or { ok:false, error }. */
export function validateChat(body) {
  if (!body || typeof body !== "object") return { ok: false, error: "Body must be JSON." };
  const { instructions, prompt } = body;
  if (typeof prompt !== "string" || prompt.trim().length === 0) return { ok: false, error: "prompt is required." };
  if (prompt.length > MAX_PROMPT) return { ok: false, error: "prompt is too long." };
  if (instructions !== undefined && (typeof instructions !== "string" || instructions.length > MAX_INSTRUCTIONS)) {
    return { ok: false, error: "instructions is invalid or too long." };
  }
  return { ok: true, value: { instructions: instructions ?? "", prompt } };
}
