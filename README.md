# Trim APK (Android apps)

Two independent Flutter projects, no shared package: `customer/` and `salon/`. The API contract (platform spec section 6) is the only coupling.

## Customer app

_(Maintained by the customer app work.)_

## Salon app

`salon/` is the salon-side Android app (`com.tokenburners.trim.salon`, label "Trim Salon", min SDK 24). Flutter 3.47 / Dart 3.13, GetX. Used at the salon counter by owners and staff for the daily queue, QR check-in, walk-ins, billing and setup. It is an independent project: no shared package with `customer/`; the only coupling is the REST contract in the platform spec (section 6).

### What it does
Login (staff or owner, `client: salon_app`, salon switcher when there are several memberships), permission-aware home (today's queue grouped by staff, next-up card), QR scanner with manual-code fallback and unmistakable result screens (checked in / already checked in / wrong salon / outside window / invalid QR) with haptics, walk-in booking from the availability endpoint, day view + booking detail (reschedule with optimistic `version` lock, cancel, no-show, complete), quick bill (services/custom items, discount, split payments across the salon's enabled methods, idempotency key, PDF share sheet), bills history + void, services and prices (from templates or custom), staff (add with temp password, role change, deactivate/reactivate, per-staff services, plan-limit message), roles (view; editor only on Pro), payment methods + UPI id, salon profile / logo / opening hours / closures, reviews + replies, basic analytics, subscription status banner and read-only mode, account (change password, sign out).

### Run
```
cd salon
flutter pub get
flutter run --dart-define=USE_MOCK=true                 # no backend: in-memory fixtures
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/v1   # against a local Trim-BE (emulator -> host)
flutter run --dart-define-from-file=dart_defines.json   # same, from a local (gitignored) file
```
Mock logins (any password of 8+ characters): `owner` (Pro trial), `multi` (two salons, shows the switcher), `stylist`, `reception`, `expired` (read-only mode), `pastdue`, `starter` (staff limit reached, no custom roles). Mock QR codes for the scanner's manual entry are `MockRepository.demoQr`, `alreadyQr`, `outOfWindowQr` (see `lib/data/mock_repository.dart`).

### Build-time defines (non-secret; there are no secrets in the app)
| Define | Default | Purpose |
|---|---|---|
| `API_BASE_URL` | `http://10.0.2.2:3000/v1` | Trim API base URL including `/v1` (`10.0.2.2` is the host machine seen from the Android emulator). Cleartext HTTP is allowed in debug builds only. |
| `USE_MOCK` | `false` | `true` serves in-memory fixtures instead of calling the API. |
| `WEBSITE_URL` | `https://trim.tokenburners.co.in` | Where "manage plan" / "contact support" links open. |

Copy `dart_defines.example.json` (or see `.env.example`) to `dart_defines.json` for local values; `.env`, `dart_defines.json`, `key.properties`, `*.jks`, `*.keystore`, `google-services.json` are gitignored.

### Test / analyze / build
```
flutter analyze
flutter test
flutter build apk --debug      # needs the Android SDK with cmdline-tools + accepted licences
```

### Structure (`salon/lib`)
`core/` config, API client (dio + single-flight refresh-on-401), secure token store, permissions, formatting, QR peek. `data/` models, `TrimRepository` interface, `ApiRepository`, `MockRepository`. `controllers/` GetX controllers (UI state only; HTTP lives in repositories). `ui/` pages and widgets. `services/` bill PDF and image compression. `theme/tokens.dart` is copied from `brand-kit/tokens.dart`.
