# Resume Builder backend API

Base URL: the Lambda Function URL. All bodies are JSON. Errors look like `{ "error": "message" }`.

Two kinds of caller:

- **Device**: anonymous. `POST /v1/register` returns a long-lived token. Limited to `PER_DEVICE_DAILY` AI calls a day.
- **User**: signed in with Apple or Google. Gets a one-hour access token (`v2.…`) and a 90-day refresh token. Limited to `PER_USER_DAILY` AI calls a day, and can sync.

Send either as `authorization: Bearer <token>`.

## Sign in

| Route | Body | Returns |
| --- | --- | --- |
| `POST /v1/auth/apple` | `{ idToken, nonce?, name? }` | `{ accessToken, expiresIn, refreshToken, user }` |
| `POST /v1/auth/google` | `{ idToken, nonce? }` | same |
| `POST /v1/auth/refresh` | `{ refreshToken }` | a new pair. The old refresh token stops working. |
| `POST /v1/auth/logout` | `{ refreshToken }` | `{ ok: true }` |
| `GET /v1/me` | | `{ user, providers, usage, documents }` |
| `DELETE /v1/account` | | Deletes the account and all its data. |

`idToken` is the identity token from Sign in with Apple or Google Sign-In. The server checks the signature, issuer, audience and expiry. Apple only sends the person's name the first time, so pass it as `name`. If the same verified email signs in with the other provider, it joins the same account.

## AI

| Route | Body | Returns |
| --- | --- | --- |
| `POST /v1/ai/run` | `{ task, text?, context?, jobDescription?, tone? }` | `{ text, lines?, provider, usage }` |
| `GET /v1/ai/tasks` | | `{ tasks: [...] }` |
| `POST /v1/chat` | `{ prompt, instructions? }` | `{ text, provider, usage }` (original endpoint, kept for current app builds) |
| `GET /v1/usage` | | `{ usage: { used, limit, remaining, resetsAt, lifetime } }` |

Tasks: `improve`, `shorter`, `impact`, `fix_grammar`, `expand` (need `text`); `headline`, `summary` (need `context`); `bullets_from_speech`, `journal_entry` (need `text`, return `lines`); `tailor_bullet` (needs `text` and `jobDescription`); `job_keywords` and `cover_letter` (need `jobDescription`; `cover_letter` also uses `context`).

Every task prompt tells the model to use only facts it was given. A call that gets no answer from any provider is refunded.

## Sync

Documents are JSON objects in these collections: `resume`, `coverLetter`, `application`, `careerProfile`, `careerItem`, `achievement`, `careerSkill`, `settings`. Ids are UUIDs, the same ones the app already uses.

`POST /v1/sync/push` with `{ changes: [{ collection, id, updatedAt, deleted?, data }] }` (up to 50). `updatedAt` is milliseconds since 1970 from the device. Last write wins per document. Returns `{ accepted: [{collection,id,rev}], conflicts: [...], cursor }`. A conflict holds the newer copy on the server. Apply it locally.

`GET /v1/sync/pull?cursor=<n>&limit=<n>` returns `{ changes, cursor, hasMore }`, oldest first. Start with `cursor=0`, store the returned `cursor`, and keep pulling while `hasMore`. When you save the cursor, pull again from 5 seconds earlier next time and ignore changes you already have (compare `updatedAt`). This covers two writes landing out of order.

Deletes are tombstones (`deleted: true`, `data: null`), remembered for 120 days.

Limits: 300 KB per document, 5,000 documents per user. Photos should stay out of documents for now (add an upload route later).

## Operations

Counters (daily, lifetime, per provider, per IP) live in the usage table and expire on their own. Accounts and documents live in the data table, which has point-in-time recovery on.
