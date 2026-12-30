import { dayKey, isValidDeviceId, signToken, validateChat, verifyToken } from "./core.mjs";
import {
  ACCESS_TTL, REFRESH_TTL, newRefreshToken, newUserId, parseRefreshToken, signSession, verifyIdToken, verifySession
} from "./auth.mjs";
import { applyPush, pull, validatePush } from "./sync.mjs";
import { TASKS, buildTaskPrompt, plain, toLines, validateTask } from "./tasks.mjs";

/**
 * Request handling, with the database and the network injected so it can be tested.
 *
 * store.increment(key, limit, ttlSeconds) -> the new count (1 or more) when the counter was below the
 *   limit and has been increased, or 0 when the limit is already reached.
 * store.get(key) -> current count.  store.refund(key) -> gives one use back.
 */
export function createHandler({ store, db, fetchFn = fetch, config, now = () => Math.floor(Date.now() / 1000) }) {
  // Providers that just failed, until a time (seconds). Lives as long as this warm Lambda container.
  const cooldowns = new Map();

  const json = (statusCode, body, headers = {}) => ({
    statusCode,
    headers: { "content-type": "application/json", ...headers },
    body: JSON.stringify(body)
  });

  /** What the app shows: uses today, the daily limit and when it resets (next UTC midnight). */
  function usageOf(used, t, limit = config.perDeviceDaily, lifetime) {
    const resetsAt = new Date((Math.floor(t / 86400) + 1) * 86400 * 1000).toISOString();
    return {
      used: Math.min(used, limit), limit, remaining: Math.max(limit - used, 0), resetsAt,
      ...(lifetime === undefined ? {} : { lifetime })
    };
  }

  const LIFETIME_TTL = 5 * 365 * 86400;
  const dailyLimitFor = (who) => (who.kind === "user" ? config.perUserDaily : config.perDeviceDaily);
  const dayKeyFor = (who, t) => `${who.kind === "user" ? "usr" : "dev"}#${who.id}#${dayKey(t)}`;
  const lifeKeyFor = (who) => `life#${who.kind}#${who.id}`;

  const readBody = (event) => {
    const raw = event.isBase64Encoded ? Buffer.from(event.body ?? "", "base64").toString() : (event.body ?? "{}");
    try { return { ok: true, value: JSON.parse(raw || "{}") }; } catch { return { ok: false }; }
  };
  const bearer = (event) => {
    const auth = event.headers?.authorization ?? event.headers?.Authorization ?? "";
    return auth.startsWith("Bearer ") ? auth.slice(7) : "";
  };

  /** Who is calling: a signed in user (v2 token) or an anonymous device. Null when the token is bad. */
  function identify(event, t) {
    const token = bearer(event);
    if (token.startsWith("v2.")) {
      const id = verifySession(token, config.tokenSecret, t);
      return id ? { kind: "user", id } : null;
    }
    const id = verifyToken(token, config.tokenSecret, t);
    return id ? { kind: "device", id } : null;
  }

  const unauthorized = () => json(401, { error: "Invalid or expired token. Sign in or register again." });

  async function usage(event) {
    const t = now();
    const who = identify(event, t);
    if (!who) return unauthorized();
    const used = await store.get(dayKeyFor(who, t));
    const lifetime = await store.get(lifeKeyFor(who));
    return json(200, { usage: usageOf(used, t, dailyLimitFor(who), lifetime) });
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
    const who = identify(event, t);
    if (!who) return unauthorized();
    const body = readBody(event);
    if (!body.ok) return json(400, { error: "Body must be JSON." });
    const checked = validateChat(body.value);
    if (!checked.ok) return json(400, { error: checked.error });
    const out = await runChat(who, checked.value, t);
    return json(out.status, out.body);
  }

  /** Counts the call against the caller's daily quota, tries each provider in turn and refunds on failure. */
  async function runChat(who, { instructions, prompt }, t) {
    const day = dayKey(t);
    const limit = dailyLimitFor(who);
    const devKey = dayKeyFor(who, t);
    const lifeKey = lifeKeyFor(who);
    const allKey = `all#${day}`;
    const used = await store.increment(devKey, limit, 2 * 86400);
    if (!used) {
      return { status: 429, body: { error: "You've used all of today's free AI. It resets at midnight UTC.", usage: usageOf(limit, t, limit) } };
    }
    if (!(await store.increment(allKey, config.globalDaily, 2 * 86400))) {
      await store.refund(devKey);
      return { status: 429, body: { error: "The free AI is busy today. Try again tomorrow.", usage: usageOf(used - 1, t, limit) } };
    }
    const lifetime = await store.increment(lifeKey, 1e12, LIFETIME_TTL);
    // A request that gets no answer shouldn't cost the user one of their daily uses.
    const giveBack = async () => { await store.refund(devKey); await store.refund(allKey); await store.refund(lifeKey); };

    const messages = [];
    if (instructions) messages.push({ role: "system", content: instructions });
    messages.push({ role: "user", content: prompt });

    const providers = config.providers ?? [];
    if (providers.length === 0) { await giveBack(); return { status: 500, body: { error: "No AI provider is configured." } }; }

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
      return { status: 200, body: { text, provider: p.name, usage: usageOf(used, t, limit, lifetime) } };
    }

    await giveBack();
    const after = usageOf(used - 1, t, limit);
    return sawRateLimit
      ? { status: 429, body: { error: "The free AI is busy right now. Try again in a minute.", usage: after } }
      : { status: 502, body: { error: "The AI providers are unavailable right now.", usage: after } };
  }

  /** Named assistant tasks. The prompts live on the server, so the app only sends the text. */
  async function aiRun(event) {
    const t = now();
    const who = identify(event, t);
    if (!who) return unauthorized();
    const body = readBody(event);
    if (!body.ok) return json(400, { error: "Body must be JSON." });
    const checked = validateTask(body.value);
    if (!checked.ok) return json(400, { error: checked.error });

    const out = await runChat(who, buildTaskPrompt(checked.task, checked.input), t);
    if (out.status !== 200) return json(out.status, out.body);
    const text = plain(out.body.text);
    const result = { ...out.body, task: body.value.task, text };
    if (checked.task.lines) result.lines = toLines(text, { bullets: checked.task.bullets === true });
    return json(200, result);
  }

  // MARK: Accounts

  const needDb = () => (db ? null : json(503, { error: "Accounts are not set up on this server." }));

  const publicUser = (u) => ({ id: u.userId, email: u.email ?? "", name: u.name ?? "", createdAt: u.createdAt });

  async function issueSession(user, t) {
    const refresh = newRefreshToken(user.userId);
    await db.put({
      pk: `USER#${user.userId}`, sk: `RT#${refresh.hash}`, expiresAt: t + REFRESH_TTL
    });
    return {
      accessToken: signSession(user.userId, config.tokenSecret, t),
      expiresIn: ACCESS_TTL,
      refreshToken: refresh.token,
      user: publicUser(user)
    };
  }

  async function signIn(event, provider) {
    const missing = needDb();
    if (missing) return missing;
    const t = now();
    const ip = event.requestContext?.http?.sourceIp ?? "unknown";
    if (!(await store.increment(`auth#${ip}#${dayKey(t)}`, config.authPerIpDaily, 2 * 86400))) {
      return json(429, { error: "Too many sign-in attempts from this network today." });
    }
    const body = readBody(event);
    if (!body.ok) return json(400, { error: "Body must be JSON." });

    let claims;
    try {
      claims = await verifyIdToken(body.value.idToken, {
        provider, audiences: provider === "apple" ? config.appleAudiences : config.googleAudiences,
        nonce: typeof body.value.nonce === "string" ? body.value.nonce : undefined, fetchFn, now: t
      });
    } catch (err) {
      return json(401, { error: String(err?.message ?? "Invalid token.").slice(0, 100) });
    }

    const linkKey = `IDP#${provider}#${claims.sub}`;
    const link = await db.get(linkKey, "LINK");
    let user = link ? await db.get(`USER#${link.userId}`, "PROFILE") : null;

    if (!user && claims.email && claims.emailVerified) {
      // Same verified email through the other provider: it is the same person.
      const byEmail = await db.get(`EMAIL#${claims.email}`, "LINK");
      if (byEmail) user = await db.get(`USER#${byEmail.userId}`, "PROFILE");
    }
    if (!user) {
      const name = String(body.value.name ?? claims.name ?? "").trim().slice(0, 100);
      user = {
        pk: `USER#${newUserId()}`, sk: "PROFILE", userId: "", email: claims.email, name,
        createdAt: new Date(t * 1000).toISOString(), docCount: 0, providers: []
      };
      user.userId = user.pk.slice(5);
    }
    if (!user.providers.some((p) => p.provider === provider && p.sub === claims.sub)) {
      user.providers = [...user.providers, { provider, sub: claims.sub }];
    }
    if (!user.email && claims.email) user.email = claims.email;
    if (!user.name && body.value.name) user.name = String(body.value.name).trim().slice(0, 100);
    await db.put(user);
    await db.put({ pk: linkKey, sk: "LINK", userId: user.userId });
    if (claims.email && claims.emailVerified) await db.put({ pk: `EMAIL#${claims.email}`, sk: "LINK", userId: user.userId });

    return json(200, await issueSession(user, t));
  }

  async function refresh(event) {
    const missing = needDb();
    if (missing) return missing;
    const t = now();
    const body = readBody(event);
    if (!body.ok) return json(400, { error: "Body must be JSON." });
    const parsed = parseRefreshToken(body.value.refreshToken);
    if (!parsed) return json(401, { error: "Sign in again." });
    const found = await db.get(`USER#${parsed.userId}`, `RT#${parsed.hash}`);
    if (!found || found.expiresAt < t) return json(401, { error: "Sign in again." });
    const user = await db.get(`USER#${parsed.userId}`, "PROFILE");
    if (!user) return json(401, { error: "Sign in again." });
    // Each refresh token works once. The new pair replaces it.
    await db.delete(`USER#${parsed.userId}`, `RT#${parsed.hash}`);
    return json(200, await issueSession(user, t));
  }

  async function logout(event) {
    const missing = needDb();
    if (missing) return missing;
    const body = readBody(event);
    const parsed = body.ok ? parseRefreshToken(body.value.refreshToken) : null;
    if (parsed) await db.delete(`USER#${parsed.userId}`, `RT#${parsed.hash}`);
    return json(200, { ok: true });
  }

  /** The signed in user, or an error response. */
  async function requireUser(event, t) {
    const missing = needDb();
    if (missing) return { error: missing };
    const who = identify(event, t);
    if (!who || who.kind !== "user") return { error: unauthorized() };
    const user = await db.get(`USER#${who.id}`, "PROFILE");
    if (!user) return { error: json(401, { error: "This account no longer exists." }) };
    return { user };
  }

  async function me(event) {
    const t = now();
    const r = await requireUser(event, t);
    if (r.error) return r.error;
    const used = await store.get(dayKeyFor({ kind: "user", id: r.user.userId }, t));
    const lifetime = await store.get(lifeKeyFor({ kind: "user", id: r.user.userId }));
    return json(200, {
      user: publicUser(r.user), providers: r.user.providers.map((p) => p.provider),
      usage: usageOf(used, t, config.perUserDaily, lifetime), documents: r.user.docCount ?? 0
    });
  }

  /** Deletes the account and everything stored for it. Required by the App Store for apps with sign-in. */
  async function deleteAccount(event) {
    const t = now();
    const r = await requireUser(event, t);
    if (r.error) return r.error;
    const { user } = r;
    for (const p of user.providers) await db.delete(`IDP#${p.provider}#${p.sub}`, "LINK");
    if (user.email) {
      const emailLink = await db.get(`EMAIL#${user.email}`, "LINK");
      if (emailLink?.userId === user.userId) await db.delete(`EMAIL#${user.email}`, "LINK");
    }
    await db.deleteAll(`USER#${user.userId}`);
    return json(200, { ok: true });
  }

  // MARK: Sync

  async function syncPush(event) {
    const t = now();
    const r = await requireUser(event, t);
    if (r.error) return r.error;
    const body = readBody(event);
    if (!body.ok) return json(400, { error: "Body must be JSON." });
    if (!(await store.increment(`sync#${r.user.userId}#${dayKey(t)}`, config.syncPerUserDaily, 2 * 86400))) {
      return json(429, { error: "Too many sync requests today." });
    }
    const checked = validatePush(body.value, t * 1000);
    if (!checked.ok) return json(400, { error: checked.error });
    return json(200, await applyPush({ db, userId: r.user.userId, changes: checked.changes, nowMs: t * 1000 }));
  }

  async function syncPull(event) {
    const t = now();
    const r = await requireUser(event, t);
    if (r.error) return r.error;
    const q = event.queryStringParameters ?? {};
    return json(200, await pull({ db, userId: r.user.userId, cursor: q.cursor, limit: q.limit }));
  }

  return async function handler(event) {
    const method = event.requestContext?.http?.method ?? event.httpMethod;
    const path = event.rawPath ?? event.path ?? "/";
    try {
      if (method === "GET" && path === "/health") return json(200, { ok: true });
      if (method === "POST" && path === "/v1/register") return await register(event);
      if (method === "POST" && path === "/v1/chat") return await chat(event);
      if (method === "GET" && path === "/v1/usage") return await usage(event);
      if (method === "POST" && path === "/v1/ai/run") return await aiRun(event);
      if (method === "POST" && path === "/v1/auth/apple") return await signIn(event, "apple");
      if (method === "POST" && path === "/v1/auth/google") return await signIn(event, "google");
      if (method === "POST" && path === "/v1/auth/refresh") return await refresh(event);
      if (method === "POST" && path === "/v1/auth/logout") return await logout(event);
      if (method === "GET" && path === "/v1/me") return await me(event);
      if (method === "DELETE" && path === "/v1/account") return await deleteAccount(event);
      if (method === "POST" && path === "/v1/sync/push") return await syncPush(event);
      if (method === "GET" && path === "/v1/sync/pull") return await syncPull(event);
      if (method === "GET" && path === "/v1/ai/tasks") return json(200, { tasks: Object.keys(TASKS) });
      return json(404, { error: "Not found." });
    } catch (err) {
      console.error("Unhandled error", err);
      return json(500, { error: "Something went wrong." });
    }
  };
}
