# KT Guide — Salon App

> Detailed gotchas and contract notes: `../docs/KT_Guide.md` (Salon app section).

## Quick start

```bash
cd Trim-APK/salon
flutter pub get

# Mock mode (no backend needed)
flutter run --dart-define=USE_MOCK=true
# Sign in as: owner, stylist, expired, ... (any 8+ char password)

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
| API paths / payload shapes | `lib/data/api_repository.dart` |
| All data models | `lib/data/models.dart` |
| A screen's logic | Controller in `lib/controllers/`, page in `lib/ui/` |
| Who can do what | `lib/core/permissions.dart` (`Access`), gate in the page |
| QR scan result states | `lib/controllers/scan_controller.dart` |
| Bill calculation rules | `lib/controllers/bill_calc.dart` |
| Theme/colours | `lib/theme/tokens.dart` (copy of `brand-kit/tokens.dart`) |
| Demo data / mock users | `lib/data/mock_repository.dart` |
| DI wiring | `lib/app.dart` (`AppDeps.init()`) |
| Legal URLs | `lib/core/config.dart` |

## Adding a feature

1. Add method to `TrimRepository` (`lib/data/repository.dart`)
2. Implement in `ApiRepository` and `MockRepository`
3. Add a controller using `Loadable` (`runLoad`), register in `ui/scope.dart` if tab-scoped
4. Build the page with `LoadView` (skeleton / retry / stale banner)
5. Gate buttons on `session.access`; route write errors through `session.fail(e)`
6. Write a controller test using `signedIn('owner')` from `test/helpers/fixtures.dart`

## Key gotchas

- **No secrets in app code** — only `--dart-define` values
- **Permissions are UI-only** — server is authoritative, always handle 403
- **`Access.canWrite`** folds in read-only mode — use `can...` getters, not raw permission strings
- **Idempotency keys must change when body changes** — otherwise API returns 422
- **429 retries** — `RateLimitInterceptor` handles retries automatically (capped at 3)
- **`GET /subscription` is owner-only** — non-owners use login membership data
- **Slot times are UTC** — UI shows device-local time (assumes same timezone as salon)
- **Release builds require HTTPS** `API_BASE_URL` — cleartext only in debug
- **Camera permission** — `mobile_scanner` requests on first scan; manual entry stays available if denied
- **PDF bills use "Rs."** — PDF core fonts lack the ₹ glyph

## Build release APK

```bash
flutter build apk --release \
  --dart-define=API_BASE_URL=https://trim-tokenburners-api.onrender.com/v1 \
  --dart-define=WEBSITE_URL=https://trim.tokenburners.co.in
```

Output: `build/app/outputs/flutter-apk/app-release.apk`
