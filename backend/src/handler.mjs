import { dayKey, isValidDeviceId, signToken, validateChat, verifyToken } from "./core.mjs";

/**
 * Request handling, with the database and the network injected so it can be tested.
 *
 * store.increment(key, limit, ttlSeconds) -> the new count (1 or more) when the counter was below the
 *   limit and has been increased, or 0 when the limit is already reached.
 * store.get(key) -> current count.  store.refund(key) -> gives one use back.
 */
export function createHandler({ store, fetchFn = fetch, config, now = () => Math.floor(Date.now() / 1000) }) {
  // Providers that just failed, until a time (seconds). Lives as long as this warm Lambda container.
  const cooldowns = new Map();

  const json = (statusCode, body, headers = {}) => ({
    statusCode,
    headers: { "content-type": "application/json", ...headers },
    body: JSON.stringify(body)
  });

  /** What the app shows: uses today, the daily limit and when it resets (next UTC midnight). */
  function usageOf(used, t) {
    const limit = config.perDeviceDaily;
    const resetsAt = new Date((Math.floor(t / 86400) + 1) * 86400 * 1000).toISOString();
    return { used: Math.min(used, limit), limit, remaining: Math.max(limit - used, 0), resetsAt };
  }

  function authenticate(event, t) {
    const auth = event.headers?.authorization ?? event.headers?.Authorization ?? "";
    return verifyToken(auth.startsWith("Bearer ") ? auth.slice(7) : "", config.tokenSecret, t);
  }

  async function usage(event) {
    const t = now();
    const deviceId = authenticate(event, t);
    if (!deviceId) return json(401, { error: "Invalid or expired token. Register again." });
    const used = await store.get(`dev#${deviceId}#${dayKey(t)}`);
    return json(200, { usage: usageOf(used, t) });
  }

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
    const t = now();
    const deviceId = authenticate(event, t);
    if (!deviceId) return json(401, { error: "Invalid or expired token. Register again." });

    let body;
    try { body = JSON.parse(event.body ?? "{}"); } catch { return json(400, { error: "Body must be JSON." }); }
    const checked = validateChat(body);
    if (!checked.ok) return json(400, { error: checked.error });

    const day = dayKey(t);
    const devKey = `dev#${deviceId}#${day}`;
    const allKey = `all#${day}`;
    const used = await store.increment(devKey, config.perDeviceDaily, 2 * 86400);
    if (!used) {
      return json(429, { error: "You've used all of today's free AI. It resets at midnight UTC.", usage: usageOf(config.perDeviceDaily, t) });
    }
    if (!(await store.increment(allKey, config.globalDaily, 2 * 86400))) {
      await store.refund(devKey);
      return json(429, { error: "The free AI is busy today. Try again tomorrow.", usage: usageOf(used - 1, t) });
    }
    // A request that gets no answer shouldn't cost the user one of their daily uses.
    const giveBack = async () => { await store.refund(devKey); await store.refund(allKey); };

    const messages = [];
    if (checked.value.instructions) messages.push({ role: "system", content: checked.value.instructions });
    messages.push({ role: "user", content: checked.value.prompt });

    const providers = config.providers ?? [];
    if (providers.length === 0) { await giveBack(); return json(500, { error: "No AI provider is configured." }); }

    let sawRateLimit = false;
    for (const p of providers) {
      // Skip providers that are cooling down after a 429/5xx, or that used up their daily budget.
      if ((cooldowns.get(p.name) ?? 0) > t) { sawRateLimit = true; continue; }
      if (!(await store.increment(`prov#${p.name}#${day}`, p.dailyLimit, 2 * 86400))) { sawRateLimit = true; continue; }

      let res;
      try {
        res = await fetchFn(p.url, {
          method: "POST",
          headers: { "content-type": "application/json", authorization: `Bearer ${p.key}` },
          body: JSON.stringify({ model: p.model, messages, temperature: 0.4, max_tokens: 1500 }),
          signal: AbortSignal.timeout(config.providerTimeoutMs ?? 9000)
        });
      } catch (err) {
        console.warn(`${p.name} unreachable: ${String(err?.message ?? err).slice(0, 120)}`);
        cooldowns.set(p.name, t + 30);
        continue;
      }
      if (!res.ok) {
        // The provider's error text never contains our key, so it is safe to log for debugging.
        const detail = (await res.text?.().catch(() => "") ?? "").replace(/\s+/g, " ").slice(0, 300);
        console.warn(`${p.name} failed: ${res.status} ${detail}`);
        const outOfCredit = res.status === 429 && /insufficient_quota|no credits|billing/i.test(detail);
        if (outOfCredit) cooldowns.set(p.name, t + 3600);                     // needs a human, don't keep retrying
        else if (res.status === 429) { sawRateLimit = true; cooldowns.set(p.name, t + 60); }
        else if (res.status === 401 || res.status === 403 || res.status === 404) cooldowns.set(p.name, t + 600); // bad key or retired model
        else cooldowns.set(p.name, t + 30);
        continue;
      }

      const data = await res.json().catch(() => null);
      const text = data?.choices?.[0]?.message?.content;
      if (typeof text !== "string" || !text.trim()) { console.warn(`${p.name} sent an empty answer`); continue; }
      console.log(`answered by ${p.name}`);
      return json(200, { text, provider: p.name, usage: usageOf(used, t) });
    }

    await giveBack();
    const after = usageOf(used - 1, t);
    return sawRateLimit
      ? json(429, { error: "The free AI is busy right now. Try again in a minute.", usage: after })
      : json(502, { error: "The AI providers are unavailable right now.", usage: after });
  }

  return async function handler(event) {
    const method = event.requestContext?.http?.method ?? event.httpMethod;
    const path = event.rawPath ?? event.path ?? "/";
    try {
      if (method === "GET" && path === "/health") return json(200, { ok: true });
      if (method === "POST" && path === "/v1/register") return await register(event);
      if (method === "POST" && path === "/v1/chat") return await chat(event);
      if (method === "GET" && path === "/v1/usage") return await usage(event);
      return json(404, { error: "Not found." });
    } catch (err) {
      console.error("Unhandled error", err);
      return json(500, { error: "Something went wrong." });
    }
  };
}
