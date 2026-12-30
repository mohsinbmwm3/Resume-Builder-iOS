# Resume Builder for Android

Kotlin, Jetpack Compose and Room. It is a faithful port of the iPhone app and uses the same JSON document format, so resumes sync between iPhone, iPad and Android through the backend.

## Set up

1. Install Android Studio (Koala or newer) with JDK 17.
2. Open the `android/` folder. Let Gradle sync. The repo has the wrapper properties but not the wrapper jar, so if Android Studio asks, accept its Gradle download, or run `gradle wrapper --gradle-version 8.9` once.
3. Copy `local.properties.example` to `local.properties` and fill in the values you need. This file is git-ignored.

| Key | Purpose |
| --- | --- |
| `APP_ID` | Application ID for your build. Blank uses `com.resumebuilder.app`. |
| `AI_PROXY_URL` | Backend base URL with no trailing slash. Blank runs the app without hosted AI and sync. |
| `GOOGLE_WEB_CLIENT_ID` | Google OAuth **Web** client ID, used for Credential Manager sign-in. |
| `SUPPORT_EMAIL` | Where "Send feedback" emails go. |
| `STORE_FILE`, `STORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` | Release signing, optional. |

The backend's `GOOGLE_AUDIENCES` setting must include the same Web client ID, or sign-in is rejected.

## Run the checks

```
./gradlew testDebugUnitTest
```

## What differs from iPhone

- AI runs in the cloud through the backend, or with your own Gemini, Groq or OpenRouter key. There is no on-device model, so the chat Assistant that edits a design is not included.
- Voice input uses Android speech recognition. Scanning uses ML Kit text recognition and the document scanner.
- PDFs are made with Android's `PdfDocument`, which cannot add tappable links.
- Sign in with Apple is not offered.

## Keep private details out of git

Never commit real application IDs, signing details, the server address or OAuth client IDs. They belong only in `local.properties`.
