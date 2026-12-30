import { dayKey, isValidDeviceId, signToken, validateChat, verifyToken } from "./core.mjs";

/**
 * Request handling, with the database and the network injected so it can be tested.
 *
 * store.increment(key, limit, ttlSeconds) -> true when the counter was below the limit and has been
 * increased, false when the limit is already reached.
 */
export function createHandler({ store, fetchFn = fetch, config, now = () => Math.floor(Date.now() / 1000) }) {
  const json = (statusCode, body, headers = {}) => ({
    statusCode,
    headers: { "content-type": "application/json", ...headers },
    body: JSON.stringify(body)
  });

  async function register(event) {
    const ip = event.requestContext?.http?.sourceIp ?? "unknown";
    let body;
    try { body = JSON.parse(event.body ?? "{}"); } catch { return json(400, { error: "Body must be JSON." }); }
    if (!isValidDeviceId(body.deviceId)) return json(400, { error: "deviceId must be a UUID." });

    const t = now();
    const day = dayKey(t);
    // Stops one source from minting endless device ids to dodge the per-device quota.
    if (!(await store.increment(`reg#${ip}#${day}`, config.registerPerIpPerDay, 2 * 86400))) {
      return json(429, { error: "Too many registrations from this network today." });
    }
    return json(200, { token: signToken(body.deviceId, config.tokenSecret, t) });
  }

  async function chat(event) {
    const auth = event.headers?.authorization ?? event.headers?.Authorization ?? "";
    const token = auth.startsWith("Bearer ") ? auth.slice(7) : "";
    const t = now();
    const deviceId = verifyToken(token, config.tokenSecret, t);
    if (!deviceId) return json(401, { error: "Invalid or expired token. Register again." });

    let body;
    try { body = JSON.parse(event.body ?? "{}"); } catch { return json(400, { error: "Body must be JSON." }); }
    const checked = validateChat(body);
    if (!checked.ok) return json(400, { error: checked.error });

    const day = dayKey(t);
    if (!(await store.increment(`dev#${deviceId}#${day}`, config.perDeviceDaily, 2 * 86400))) {
      return json(429, { error: "Daily limit reached for this device. Try again tomorrow." });
    }
    if (!(await store.increment(`all#${day}`, config.globalDaily, 2 * 86400))) {
      return json(429, { error: "The free AI is busy today. Try again tomorrow." });
    }

    const messages = [];
    if (checked.value.instructions) messages.push({ role: "system", content: checked.value.instructions });
    messages.push({ role: "user", content: checked.value.prompt });

    let res;
    try {
      res = await fetchFn(config.upstreamUrl, {
        method: "POST",
        headers: { "content-type": "application/json", authorization: `Bearer ${config.upstreamKey}` },
        body: JSON.stringify({ model: config.upstreamModel, messages, temperature: 0.4, max_tokens: 1500 }),
        signal: AbortSignal.timeout(25000)
      });
    } catch {
      return json(502, { error: "The AI provider could not be reached." });
    }
    if (res.status === 429) return json(429, { error: "The free AI is busy right now. Try again in a minute." });
    if (!res.ok) return json(502, { error: `The AI provider returned ${res.status}.` });

    const data = await res.json().catch(() => null);
    const text = data?.choices?.[0]?.message?.content;
    if (typeof text !== "string" || !text.trim()) return json(502, { error: "The AI provider sent an empty answer." });
    return json(200, { text });
  }

  return async function handler(event) {
    const method = event.requestContext?.http?.method ?? event.httpMethod;
    const path = event.rawPath ?? event.path ?? "/";
    try {
      if (method === "GET" && path === "/health") return json(200, { ok: true });
      if (method === "POST" && path === "/v1/register") return await register(event);
      if (method === "POST" && path === "/v1/chat") return await chat(event);
      return json(404, { error: "Not found." });
    } catch (err) {
      console.error("Unhandled error", err);
      return json(500, { error: "Something went wrong." });
    }
  };
}
