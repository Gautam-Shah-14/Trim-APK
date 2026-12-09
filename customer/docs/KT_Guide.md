# KT Guide — Customer App

> Detailed gotchas and contract notes: `../docs/KT_Guide.md` (Customer app section).

## Quick start

```bash
cd Trim-APK/customer
flutter pub get

# Mock mode (no backend needed)
flutter run --dart-define=USE_MOCK=true

# Against local API (emulator)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/v1

# Against production API
flutter run --dart-define=API_BASE_URL=https://trim-tokenburners-api.onrender.com/v1 --dart-define=WEBSITE_URL=https://trim.tokenburners.co.in

# Checks
flutter analyze
flutter test
```

## Where to find things

| Task | File(s) |
|---|---|
| Add a route | `lib/app/routes.dart` |
| Wire a new service/repo | `lib/app/deps.dart` |
| API request shapes | `lib/data/remote_repositories.dart` |
| All data models | `lib/data/models.dart` |
| Feature controller + page | `lib/features/<name>/` |
| Face shape logic | `lib/studio/face_shape.dart` |
| Notification scheduling rules | `lib/notifications/notification_planner.dart` |
| Brand tokens (colours, spacing) | `lib/app/tokens.dart` (copy of `brand-kit/tokens.dart`) |
| Legal URLs | `lib/app/config.dart` |

## Adding a feature

1. Add model to `data/models.dart`, methods to interface in `data/repositories.dart`
2. Implement in `remote_repositories.dart` (paths from spec §6) and `mock_repositories.dart`
3. Create a GetX controller in `features/<name>/` using `ViewState`
4. Create the page, use `SkeletonList` / `EmptyState` / `ErrorState` patterns
5. Register the route in `routes.dart`
6. Write a controller test against the mock repo

## Key gotchas

- **No secrets in app code** — only `--dart-define` values
- **Face analysis is Android-only** — Kotlin method channel, can't run in `flutter test`
- **Notifications can't be tested in `flutter test`** — verify on device
- **Countdown uses server time** — wrong device clock = wrong timer (server decides)
- **429 retries** — GETs auto-retry (bounded); writes never retry
- **Release builds require HTTPS** `API_BASE_URL` — cleartext only in debug
- **`google_fonts` needs network on first run** — cached after that

## Build release APK

```bash
flutter build apk --release \
  --dart-define=API_BASE_URL=https://trim-tokenburners-api.onrender.com/v1 \
  --dart-define=WEBSITE_URL=https://trim.tokenburners.co.in
```

Output: `build/app/outputs/flutter-apk/app-release.apk`
