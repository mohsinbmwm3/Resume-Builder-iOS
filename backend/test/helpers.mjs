import { generateKeyPairSync, createSign } from "node:crypto";
import { createHandler } from "../src/handler.mjs";
import { clearKeyCache } from "../src/auth.mjs";

export const SECRET = "x".repeat(40);
export const NOW = 1_800_000_000;

export function memoryStore() {
  const counts = new Map();
  return {
    async increment(key, limit) {
      const n = counts.get(key) ?? 0;
      if (n >= limit) return 0;
      counts.set(key, n + 1);
      return n + 1;
    },
    async get(key) { return counts.get(key) ?? 0; },
    async refund(key) { counts.set(key, Math.max((counts.get(key) ?? 0) - 1, 0)); }
  };
}

/** The same operations as the DynamoDB version in index.mjs, kept in a Map. */
export function memoryDb() {
  const items = new Map();
  const k = (pk, sk) => `${pk}|${sk}`;
  return {
    items,
    async get(pk, sk) { const v = items.get(k(pk, sk)); return v ? structuredClone(v) : null; },
    async put(item) { items.set(k(item.pk, item.sk), structuredClone(item)); },
    async delete(pk, sk) { items.delete(k(pk, sk)); },
    async putDocIfNotOlder(item) {
      const cur = items.get(k(item.pk, item.sk));
      if (cur && cur.updatedAt > item.updatedAt) return false;
      items.set(k(item.pk, item.sk), structuredClone(item));
      return true;
    },
    async addCapped(pk, sk, field, n, max) {
      const cur = items.get(k(pk, sk));
      if (!cur) return false;
      if ((cur[field] ?? 0) >= max) return false;
      cur[field] = (cur[field] ?? 0) + n;
      return true;
    },
    async queryRev(gsi1pk, after, limit) {
      return [...items.values()].filter((i) => i.gsi1pk === gsi1pk && i.gsi1sk > after)
        .sort((a, b) => a.gsi1sk - b.gsi1sk).slice(0, limit).map((i) => structuredClone(i));
    },
    async deleteAll(pk) { for (const [key, v] of [...items]) if (v.pk === pk) items.delete(key); }
  };
}

export const req = (method, path, body, headers = {}, query) => ({
  rawPath: path, requestContext: { http: { method, sourceIp: "1.2.3.4" } },
  headers, queryStringParameters: query, body: body === undefined ? undefined : JSON.stringify(body)
});
export const parse = (res) => JSON.parse(res.body);

/** A fake Apple or Google: a real RSA key pair, a JWKS response and a function that signs id tokens. */
export function fakeIdp(issuer = "https://appleid.apple.com", kid = "k1") {
  const { publicKey, privateKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
  const jwk = { ...publicKey.export({ format: "jwk" }), kid, alg: "RS256", use: "sig" };
  const mint = (claims, opts = {}) => {
    const header = Buffer.from(JSON.stringify({ alg: "RS256", kid: opts.kid ?? kid })).toString("base64url");
    const payload = Buffer.from(JSON.stringify({ iss: issuer, exp: NOW + 600, ...claims })).toString("base64url");
    const sig = createSign("RSA-SHA256").update(`${header}.${payload}`).sign(opts.key ?? privateKey).toString("base64url");
    return `${header}.${payload}.${sig}`;
  };
  return { jwk, mint, privateKey };
}

export function setup({ config = {}, idps = {}, ai } = {}) {
  clearKeyCache();
  const db = memoryDb();
  const store = memoryStore();
  const fetchFn = async (url, init) => {
    for (const [host, idp] of Object.entries(idps)) {
      if (String(url).includes(host)) return { ok: true, status: 200, json: async () => ({ keys: [idp.jwk] }) };
    }
    if (ai) return ai(url, init);
    return { ok: true, status: 200, json: async () => ({ choices: [{ message: { content: "Hello" } }] }) };
  };
  const full = {
    tokenSecret: SECRET,
    providers: [{ name: "a", url: "https://ai.example", key: "k", model: "m", dailyLimit: 1000 }],
    perDeviceDaily: 2, perUserDaily: 4, globalDaily: 1000, registerPerIpPerDay: 5,
    authPerIpDaily: 50, syncPerUserDaily: 1000,
    appleAudiences: ["com.example.app"], googleAudiences: ["google-client-id"], ...config
  };
  const handler = createHandler({ store, db, fetchFn, config: full, now: () => NOW });
  return { handler, db, store };
}
