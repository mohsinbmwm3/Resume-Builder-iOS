# Resume Builder for the web

The browser version of Resume Builder. It uses the same documents and the same sync server as the iPhone and Android apps, so a resume you start on your phone is waiting here after you sign in.

Built with React, Vite and TypeScript. There are no UI libraries: the design system is one stylesheet (`src/styles.css`).

## What's in it

- **Resumes:** a grid with live thumbnails, a three-tab editor (content, design, job match), and a live preview next to the form. Drag the grip handles to reorder sections, items and bullets. Save as PDF uses the browser's print dialog, with the right page size.
- **Job match:** paste a job post and see which of its key words your resume already says, as you type. It runs in the browser.
- **Career:** one profile with jobs, education, certifications, projects, achievements and skills. "New resume, from career" builds a resume from it, and can favour achievements that fit a job description.
- **Free-form resumes:** a blank page with text and picture blocks you drag, resize and style.
- **Welcome page:** shown on a first visit with nothing saved; reachable later from the command palette.
- **Cover letters:** a form and a letter preview. AI drafting needs an account.
- **Applications:** a board you can drag cards across, with interview rounds and a match score.
- **Account and sync:** Google sign-in, manual and automatic sync with the phone apps, AI allowance, export, delete account.
- **Extras for the web:** command palette (Cmd or Ctrl+K), dark mode, backup import and export.

Everything also works signed out. Documents are saved in the browser until you sign in and sync.

## Run it

```sh
cd web
npm install
npm run dev
```

Open the address it prints (usually http://localhost:5173).

## Turn on sign-in, sync and AI

1. Copy `.env.example` to `.env.local` (this file is git-ignored) and fill in:
   - `VITE_API_URL`: the same server address the apps use (the `AI_PROXY_URL` value).
   - `VITE_GOOGLE_CLIENT_ID`: your **Web** type OAuth client ID. It is the same one Android uses as `GOOGLE_WEB_CLIENT_ID`, and the backend already accepts it in `GOOGLE_AUDIENCES`.
2. In Google Cloud, open that Web client and add your site to **Authorised JavaScript origins**: `http://localhost:5173` for development, and your real address when you publish. Google sign-in on the web fails until this is done.
3. Restart `npm run dev`.

The backend's CORS setting already allows browser calls.

## Build and publish

```sh
npm run build   # type-checks, then writes dist/
```

`dist/` is plain static files. Host it anywhere (S3 and CloudFront, Netlify, Cloudflare Pages, GitHub Pages). Routes use the `#` part of the address, so no server rewrite rules are needed.

## Tests

```sh
npm test
```

Runs the sync decision logic (a port of the Android and iPhone logic) with Node's built-in test runner. Needs Node 22.6 or newer.

## How sync works here

The same way as on the phones: pull, then push. Each account has a ledger on this browser of what was last sent or received (a hash and a time per document). The newest edit wins, unsent edits beat a remote delete, blank placeholder documents are never uploaded, and the career profile's id is the account id. Documents are kept as plain JSON in the apps' own format, and fields this version doesn't know about are kept when it saves, so it never strips something a newer app wrote.

## Known limits in this first pass

- Free-form resumes can be edited here with text and picture blocks. Phone-only effects, if any are added later, will print but not edit.
- Six templates are drawn natively. The other eight map to the closest one.
- Browser storage isn't encrypted, and the sign-in tokens live in local storage. Production builds ship a strict content security policy to limit what injected script could do, but don't use it on a shared computer. Moving tokens to an HttpOnly cookie needs a backend change and is planned.
- Voice input, scanning a paper resume and the on-device Assistant stay on the phones.
