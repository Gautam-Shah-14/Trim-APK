# Trim Salon App

Android app for salon owners and staff to manage the daily queue, bookings, check-in, bills and salon setup.

- Package: `com.tokenburners.trim.salon`
- Stack: Flutter 3.47, Dart 3.13, GetX
- API contract: `../../Trim-BE/docs/superpowers/specs/2026-11-01-trim-platform-design.md` (section 6)
- This is an independent Flutter project; it does not import code from the customer app.

## Run

```powershell
flutter pub get
flutter run --dart-define=USE_MOCK=true
```

To connect an Android emulator to a local Trim API on the host:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/v1
```

Or copy `dart_defines.example.json` to the gitignored `dart_defines.json` and use `flutter run --dart-define-from-file=dart_defines.json`.

Mock users include `owner`, `multi`, `stylist`, `reception`, `expired`, `pastdue` and `starter`; use any password with at least eight characters. Manual QR examples are available as `MockRepository.demoQr`, `alreadyQr` and `outOfWindowQr` in `lib/data/mock_repository.dart`.

## Configuration

| Define | Default | Purpose |
|---|---|---|
| `API_BASE_URL` | `http://10.0.2.2:3000/v1` | API root including `/v1`; use HTTPS in release builds. |
| `USE_MOCK` | `false` | Use in-memory fixtures when `true`. |
| `WEBSITE_URL` | `https://trim.tokenburners.co.in` | Manage-plan and support links. |

These values are non-secret build-time configuration. The app contains no API or payment secrets. Keep local defines, `.env`, signing keys and `google-services.json` out of git.

## Features

- Role- and permission-aware queue, day view, bookings and QR check-in with manual fallback.
- Walk-ins, booking reschedule with version checks, cancel, no-show and completion.
- Bills with discount, split payment, idempotent create, PDF share, history and void.
- Services and prices, staff and roles, payment methods, salon profile/hours/closures, reviews/replies and basic analytics.
- Subscription status and read-only mode; server permissions and entitlements remain authoritative.

## Checks

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

An APK build requires Android SDK command-line tools and accepted licences. The tests cover permission gating, QR result mapping, bill calculations, API refresh and controller flows.

## Project layout

- `lib/core/` — API client, secure token storage, permission helpers and formatting.
- `lib/data/` — models, repository interface, API and mock implementations.
- `lib/controllers/` — GetX state and actions.
- `lib/ui/` — screens and widgets.
- `lib/services/` — bill PDF and image compression.
- `test/` — unit, controller and UI smoke tests.

See the shared [`../README.md`](../README.md), [`../docs/Architecture.md`](../docs/Architecture.md), [`../docs/KT_Guide.md`](../docs/KT_Guide.md) and [`../docs/CHANGELOG.md`](../docs/CHANGELOG.md) for architecture, onboarding and release notes.
