export const API_URL = ((import.meta.env.VITE_API_URL as string | undefined) ?? "").replace(/\/+$/, "");
export const GOOGLE_CLIENT_ID = (import.meta.env.VITE_GOOGLE_CLIENT_ID as string | undefined) ?? "";
export const serverConfigured = API_URL.length > 0;
export const googleConfigured = serverConfigured && GOOGLE_CLIENT_ID.length > 0;

export class ApiError extends Error { constructor(message: string, public status = 0) { super(message); } }

export interface Reply { status: number; body: any }

export async function send(method: string, path: string, body?: unknown, token?: string): Promise<Reply> {
  if (!serverConfigured) throw new ApiError("This build isn't connected to a server yet.");
  let res: Response;
  try {
    res = await fetch(`${API_URL}/${path}`, {
      method,
      headers: { ...(body !== undefined ? { "content-type": "application/json" } : {}), ...(token ? { authorization: `Bearer ${token}` } : {}) },
      body: body !== undefined ? JSON.stringify(body) : undefined
    });
  } catch { throw new ApiError("Can't reach the server. Check your connection and try again."); }
  const text = await res.text();
  let parsed: any = null;
  try { parsed = text ? JSON.parse(text) : null; } catch { /* leave null */ }
  return { status: res.status, body: parsed };
}

export const serverMessage = (r: Reply): string =>
  (r.body && typeof r.body.error === "string" && r.body.error) || `Something went wrong (${r.status}).`;
