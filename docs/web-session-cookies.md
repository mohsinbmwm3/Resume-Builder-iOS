# Plan: keep web sign-in out of local storage

Status: plan only. Nothing here is built or deployed.

## Problem

The web app keeps its access and refresh tokens in the browser's local storage. Any script that runs on the page can read them. A strict content security policy lowers that risk but doesn't remove it. The safer pattern is a refresh token in an HttpOnly cookie that scripts can't read.

## Why it isn't a small change

A cookie only helps if the browser keeps it. The web app and the API are on different sites today (your own domain and `lambda-url.on.aws`). Browsers treat that cookie as third-party and increasingly block it, especially Safari and Chrome with tracking protection. So the plan needs the web app and the API on **one site**.

## Steps

1. **Put both behind one domain.** Use a CloudFront distribution: the static `web/dist` files from S3 at `/`, and the Lambda function URL at `/api/*` (origin path rewritten). Cookies set by `/api` are then first-party.
2. **Cookie rules in the backend** (`backend/src/handler.mjs`):
   - On `/v1/auth/google` and `/v1/auth/refresh`, when the request has the header `x-client: web`, set `rb_refresh=<token>; HttpOnly; Secure; SameSite=Strict; Path=/api/v1/auth; Max-Age=<refresh ttl>` and leave `refreshToken` out of the JSON body. The phone apps don't send the header, so they're unchanged.
   - On `/v1/auth/refresh` and `/v1/auth/logout`, read the token from the cookie when the body has none. Logout also clears the cookie.
   - Keep the access token short-lived and in memory only (a JavaScript variable), never in storage.
3. **Guard against cross-site requests.** With cookies, add a check that the `Origin` header matches the site on cookie-based routes, and require the `x-client: web` header (a header a plain form post can't send).
4. **Function URL CORS.** Not needed once everything is same-origin through CloudFront. Keep the current `*` setting for the phone apps and local development.
5. **Web app** (`web/src/lib/auth.ts`): drop the stored session. On load, call `/api/v1/auth/refresh` to get an access token and the user. Keep the access token in memory. Set `VITE_API_URL` to `/api`.
6. **Tests:** handler tests for cookie set, rotate, clear and origin rejection; a web test that no token appears in `localStorage`.
7. **Rollout:** ship the backend first (the web header makes it opt-in), then the web app. Existing web sessions will sign in once more.

## Cost and effort

CloudFront and S3 for a small static site cost cents a month at this scale. The backend change is about one day, the CloudFront setup about half a day.

## Decision needed

Which domain will the web app live on? The cookie and the Google sign-in origin both depend on it.
