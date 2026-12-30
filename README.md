# Resume Builder

A free, flexible resume builder for every profession, with a shared backend. One repository holds everything.

| Folder | What it is | How to run it |
| --- | --- | --- |
| [`ios/`](ios/) | iPhone and iPad app (SwiftUI, SwiftData) | `cd ios && xcodegen generate`, then open `ResumeBuilder.xcodeproj` |
| [`android/`](android/) | Android app (Kotlin, Jetpack Compose, Room) | Open `android/` in Android Studio |
| [`backend/`](backend/) | AWS Lambda API: free AI with failover, Google and Apple sign-in, sync, usage limits | `cd backend && npm test` |
| [`docs/`](docs/) | Public privacy policy and support pages (GitHub Pages) | Served from the `/docs` folder |

## How the pieces fit

```
iPhone app  ─┐
             ├──  HTTPS  ──►  Lambda (backend/)  ──►  DynamoDB (accounts, synced documents, counters)
Android app ─┘                      │
                                    └──►  AI providers (Gemini, Groq, OpenRouter, OpenAI)
```

- Both apps keep everything on the device first. Signing in is optional.
- Sync is manual and uses the same document format on both platforms, so a resume made on an iPhone opens on Android and the other way round. The format is described in [`backend/docs/API.md`](backend/docs/API.md).
- The apps never hold an AI key. The backend does.

## Private details stay out of git

Signing team IDs, bundle or application IDs, the server address and OAuth client IDs live only in local files (`ios/project.yml` and the generated Xcode project locally, `android/local.properties` on Android). A local pre-commit hook blocks commits that contain them.

## Layout notes

- `ios/appstore/` holds the App Store listing text, privacy answers and release checklist.
- `.github/workflows/` runs the backend tests and the Android unit tests on every push.
