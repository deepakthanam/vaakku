# Vaakku app

Flutter 3.50.1, Android and web PWA. The server contract is `docs/PROTOCOL.md`.

## Setup (Git Bash)

```bash
export JAVA_HOME='D:/dev/jdk/jdk-17.0.21.1+2' ANDROID_HOME=D:/dev/android
export PUB_CACHE=D:/dev/pub GRADLE_USER_HOME=D:/dev/gradle
alias flutter=/d/dev/flutter/bin/flutter
cp dart_defines.example.json dart_defines.json   # then fill in; git-ignored
flutter pub get
```

| Key | Use |
|---|---|
| `GATEWAY_URL` | `https://...`; the WebSocket uses the same host |
| `FIREBASE_API_KEY`, `FIREBASE_PROJECT_ID`, `FIREBASE_SENDER_ID` | Firebase project |
| `FIREBASE_APP_ID_ANDROID`, `FIREBASE_APP_ID_WEB` | one per platform |
| `FIREBASE_AUTH_DOMAIN`, `FIREBASE_STORAGE_BUCKET` | `AUTH_DOMAIN` is needed on web |
| `FCM_VAPID_KEY` | web push; leave empty to turn it off |
| `RECAPTCHA_KEY` | web App Check (reCAPTCHA v3); leave empty to turn it off |

There is no `google-services.json`. Phone sign-in on Android needs the SHA-1 and SHA-256 of the signing key
registered on the Firebase Android app `com.vaakku.app`.

## Check and build

```bash
flutter analyze
flutter test
node test/web/worklet_test.cjs

flutter run -d chrome --dart-define-from-file=dart_defines.json
flutter build web --release --no-web-resources-cdn --dart-define-from-file=dart_defines.json   # build/web
flutter build apk --release --dart-define-from-file=dart_defines.json
# -> build/app/outputs/flutter-apk/app-release.apk
python -m http.server 8199 -d build/web
```

The microphone needs HTTPS (or localhost) on the web.

## Release signing

Put this in `android/key.properties` (git-ignored). Without it the release build uses the debug key.

```
storeFile=vaakku.jks
storePassword=...
keyAlias=vaakku
keyPassword=...
```

`storeFile` is relative to `android/`.

## Notes

- Audio sits behind `lib/audio/audio_io.dart`. Android: `record` for capture, `VoicePlayer.kt` for playback and
  routing. Web: `web/audio/vaakku_worklet.js`.
- Interface text is in `lib/l10n/app_*.arb`.
- `firebase-messaging-sw.js` loads the same Firebase JS version as `firebase_core_web`; change both together.
- Fonts in `assets/fonts` are Noto Sans (OFL), width axis pinned; the Latin one is subset.
- AGP 9.3.1's lint crashes on JDK 17, so `android/build.gradle.kts` skips the `lintVital*` tasks below JDK 21.
- If Windows Application Control blocks `font-subset.exe`, add `--no-tree-shake-icons` to the build command.
