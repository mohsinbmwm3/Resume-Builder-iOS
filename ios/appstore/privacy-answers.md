# App Privacy answers ("nutrition label")

Enter these in App Store Connect, App Privacy. They match `docs/privacy.html` (repo root). If the app or the policy changes, update both.

## Do you or your third-party partners collect data from this app?

Yes. Only when someone signs in or uses cloud AI.

## Data types

| Type | Collected | Linked to the person | Used for tracking | Purpose |
| --- | --- | --- | --- | --- |
| Contact info: Name | Yes (signed in) | Yes | No | App functionality |
| Contact info: Email address | Yes (signed in) | Yes | No | App functionality |
| User content: Photos or videos (profile photo) | Yes (when synced) | Yes | No | App functionality |
| User content: Other user content (resumes, profile, cover letters, applications, text sent for AI) | Yes | Yes | No | App functionality |
| Identifiers: User ID | Yes (signed in) | Yes | No | App functionality |
| Identifiers: Device ID (random ID the app creates, not the advertising ID) | Yes | Yes | No | App functionality |

Everything else (location, contacts, browsing history, purchases, health, financial info, diagnostics, usage data) is **not collected**.

## Tracking

**No.** The app doesn't track people across other companies' apps or websites, and has no advertising SDKs. You don't need the App Tracking Transparency prompt.

## Third parties that receive data

Cloud AI text goes to AI providers (Google, Groq, OpenRouter) through our server. Apple asks you to declare third-party partners' collection too, so keep "Other user content" declared as above.
