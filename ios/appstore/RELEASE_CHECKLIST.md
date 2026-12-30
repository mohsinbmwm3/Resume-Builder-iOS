# Release checklist

## Before the developer account is active (done or in this folder)

- [x] App icon (`appstore/make_icon.py` draws it into the asset catalog)
- [x] Privacy policy and support pages (`docs/`)
- [x] Store listing text and privacy answers (`appstore/`)
- [ ] Fill `[SUPPORT_EMAIL]` in `docs/privacy.html` (repo root) and `docs/index.html` (repo root)
- [ ] Publish `docs/` (GitHub Pages: repo Settings, Pages, deploy from a branch, folder `/docs`). Pages serves the default branch, so merge this work into `main` first, or choose the branch in Pages settings.
- [ ] Choose the app name

## Once the developer account is active

1. **Bundle ID.** Pick your own, for example `com.<yourname>.resumebuilder`. Register it at developer.apple.com, Identifiers, and turn on **Sign in with Apple**. Set it as `PRODUCT_BUNDLE_IDENTIFIER` in your local `ios/project.yml`, and set your personal team ID. Keep both out of git.
2. **Sign in with Apple in the app.** Required by App Store guideline 4.8 because the app offers Google sign-in. Add the capability, then I add the button and the backend already accepts it.
3. **Backend settings** (Lambda environment variables): `APPLE_AUDIENCES` = the new bundle ID. Create a new iOS OAuth client in Google Cloud for the new bundle ID, then update `GOOGLE_AUDIENCES` and the local `GOOGLE_CLIENT_ID`.
4. **Create the app** in App Store Connect with the name, bundle ID and your SKU.
5. **Fill the listing**: text from `listing.md`, privacy answers from `privacy-answers.md`, URLs, age rating, category.
6. **Screenshots.** Required sizes: iPhone 6.9 inch (1320 x 2868) and iPad 13 inch (2064 x 2752). Four to six each is plenty: resume list, editor, career profile, tailoring, cover letter, job tracker.
7. **Archive and upload** from Xcode (Product, Archive, Distribute). Then test it in **TestFlight** on a real device.
8. **Real device checks**: sign in, sync between two devices, delete account, on-device AI, voice input, PDF export, offline behavior.
9. **Submit for review.**

## Before going public

- [ ] Move AI provider keys to SSM Parameter Store.
- [ ] Set an AWS Budget alert.
- [ ] Decide a daily AI cap you can afford if the app grows (`GLOBAL_DAILY` and the per-provider limits).
- [ ] Replace the drawn "G" on the sign-in button with Google's official asset, following Google's branding rules.
