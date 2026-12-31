import { auth } from "./auth";
import { ApiError, serverMessage } from "./api";

export interface AiInput { text?: string; context?: string; jobDescription?: string; tone?: string }
export interface AiResult { text: string; lines: string[] }

/** Runs one server-side AI task. Needs a signed-in account on the web, so the shared free allowance stays fair. */
export async function runAi(task: string, input: AiInput): Promise<AiResult> {
  if (!auth.signedIn) throw new ApiError("Sign in to use AI. It's free.");
  const r = await auth.authorized("POST", "v1/ai/run", { task, ...input });
  if (r.status === 429) throw new ApiError("You've used today's free AI. It resets at midnight UTC.", 429);
  if (r.status !== 200) throw new ApiError(serverMessage(r), r.status);
  void auth.refreshProfile();
  return { text: String(r.body?.text ?? ""), lines: Array.isArray(r.body?.lines) ? r.body.lines.map(String) : [] };
}
