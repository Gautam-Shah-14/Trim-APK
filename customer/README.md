# Trim Customer App

Android app for customers to discover salons, book services, check in with a QR ticket, receive bills, review completed visits, and try the on-device Style Studio.

- Package: `com.tokenburners.trim`
- Stack: Flutter 3.47, Dart 3.13, GetX
- API contract: `../../Trim-BE/docs/superpowers/specs/2026-11-01-trim-platform-design.md` (section 6)
- The customer app and salon app are independent projects; they share only the REST API contract.

## Run

```powershell
flutter pub get
flutter run --dart-define=USE_MOCK=true
```

For a local backend on an Android emulator:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/v1
```

Alternatively, copy `dart_defines.example.json` to the gitignored `dart_defines.json` and run `flutter run --dart-define-from-file=dart_defines.json`. Mock mode uses fixtures and needs no backend.

## Configuration

| Define | Default | Purpose |
|---|---|---|
| `API_BASE_URL` | `http://10.0.2.2:3000/v1` | API root including `/v1`; use HTTPS for release builds. |
| `USE_MOCK` | `false` | Use local fixtures when `true`. |
| `WEBSITE_URL` | `https://trim.tokenburners.co.in` | Base URL for legal and policy links. |

These are non-secret build-time values. The app contains no API or payment secrets. Local values belong in `dart_defines.json`; `.env`, local defines, signing keys and `google-services.json` must not be committed.

## Features

- Onboarding, account registration/login, salon discovery and detail pages.
- Booking flow with service/staff selection, availability, server hold countdown, confirmation QR, cancellation and review.
- Profile, avatar, password changes, account deletion, light/dark theme and legal links.
- Style Studio: on-device face mesh analysis, quality checks, manual face-shape override, hairstyle suggestions, gallery share card and mapped-service discovery.
- Offline hairstyle catalog fallback and mock/remote repository switching.

Face photos stay on-device. The face-shape result is a suggestion, not a guarantee; users can override it. Classifier prototypes are based on synthetic fixtures and need validation against a labelled real-face dataset before confidence scores are treated as calibrated.

## Checks

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

APK builds require Android SDK command-line tools and accepted Android licences. ML Kit Face Mesh runs on Android; unit tests use a fake analysis service.

## Project layout

- `lib/features/` — GetX feature controllers and pages.
- `lib/data/` — models, repository interfaces, remote and mock repositories.
- `lib/core/` — API client, token storage, validation and errors.
- `lib/studio/face_shape.dart` — pure Dart classifier and quality gate.
- `lib/services/` — location, photo, gallery and ML Kit adapters.
- `assets/data/hairstyles.json` — bundled offline catalog; regenerate with `node tool/gen_hairstyles.js assets/data/hairstyles.json`.
- `test/` — classifier, API/repository and controller tests.

For the shared architecture and onboarding guide, see [`../README.md`](../README.md), [`../docs/Architecture.md`](../docs/Architecture.md) and [`../docs/KT_Guide.md`](../docs/KT_Guide.md). Change history is recorded in [`../docs/CHANGELOG.md`](../docs/CHANGELOG.md).
