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
