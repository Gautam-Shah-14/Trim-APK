# AGENTS.md — Trim-APK
See `../AGENTS.md` and `CLAUDE.md` here. Two independent Flutter apps, `customer/` and `salon/`.

| Task | Command (inside `customer/` or `salon/`) |
|---|---|
| Install | `flutter pub get` |
| Analyze / test | `flutter analyze` / `flutter test` |
| Run with mocks | `flutter run --dart-define=USE_MOCK=true` |
| Debug APK | `flutter build apk --debug` |

Rules: no push; no secrets in the apps; no shared package between the apps; GetX controllers = UI state only; permission gating from login data plus graceful 403/429/409 handling; edit only your app's folder and doc section; `git add <paths>`, never `-A`.
