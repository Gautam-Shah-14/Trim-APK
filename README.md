# Trim APK (Android apps)

Two independent Flutter projects, no shared package: `customer/` and `salon/`. The API contract (platform spec section 6) is the only coupling.

## Customer app

`customer/` is the customer Android app (`com.tokenburners.trim`, label "Trim", min SDK 24). Flutter 3.47 / Dart 3.13, GetX. Customers find salons, book slots (5-minute hold), show a QR at the salon, review visits, and use **Style Studio** (on-device face shape and hairstyle ideas).

### What it does
Splash, onboarding, sign-up/login (phone or email), Explore (nearby salons via location with manual-city fallback, search, categories, pull-to-refresh, paging), salon detail (photos, hours, services, team, reviews), booking flow (services, stylist or "any", date and time, 5-minute hold with live countdown, confirm; handles 409 `SLOT_TAKEN` and `HOLD_EXPIRED`), ticket screen (big QR, screen brightness boost, cancel up to 2 h before), My bookings (upcoming/past, cancel, review for completed visits), Profile (avatar via `/media`, edit name, change password, theme, notification settings, delete account), Legal links (TokenBurners Privacy Policy, Terms of Use and Cookies Notice open in the browser), About ("A TokenBurners product"). Style Studio: photo (camera or gallery) -> on-device face mesh -> quality gate -> face shape + confidence + manual override -> hairstyle suggestions (men / women / unisex) -> "Save look to gallery" (share card via `gal`) and "Book this style" (jumps to Explore filtered by the mapped service names). Photos never leave the device.

### Run
```
cd customer
flutter pub get
flutter run --dart-define=USE_MOCK=true                          # no backend, in-memory fixtures
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/v1  # local Trim-BE from the emulator
flutter run --dart-define-from-file=dart_defines.json            # same, from a local gitignored file
```
Mock mode: any phone/email and any password signs in, except the password `wrong` (shows the error state). Mock salons, slots, holds and bookings behave like the API (hold expiry, slot conflicts, 2-hour cancel cutoff).

### Build-time defines (non-secret; the app contains no secrets)
| Define | Default | Purpose |
|---|---|---|
| `API_BASE_URL` | `http://10.0.2.2:3000/v1` | API root including `/v1`. Cleartext HTTP is only allowed in debug builds. |
| `USE_MOCK` | `false` | `true` serves fixtures instead of calling the API. |
| `WEBSITE_URL` | `https://trim.tokenburners.co.in` | Base for the short Trim product notices. (The Privacy/Terms/Cookies URLs are constants in `lib/app/config.dart`.) |

`customer/.env.example` and `customer/dart_defines.example.json` list every define. Local values go in `dart_defines.json` (gitignored together with `.env`, `key.properties`, `*.jks`, `*.keystore`, `google-services.json`).

### Test / analyze / build
```
flutter analyze
flutter test
flutter build apk --debug     # needs Android SDK + cmdline-tools + accepted licences
```

### Structure (`customer/lib`)
`app/` config, brand tokens/theme, routes, dependency wiring. `core/` ApiClient (dio, single-flight refresh-on-401), token store, validators, errors. `data/` models, repository interfaces, remote + mock implementations. `features/` GetX controllers and pages per feature. `studio/face_shape.dart` pure-Dart classifier and quality gate. `services/` location, photo picker, gallery, ML Kit wrapper. `widgets/` shared UI. Bundled offline catalog: `assets/data/hairstyles.json` (regenerate with `node tool/gen_hairstyles.js assets/data/hairstyles.json`).

### Notifications (local only)
Booking reminders (morning of the visit at 08:00 salon time, and 2 hours before), a review prompt after a completed visit and an occasional "Time for a fresh trim?" nudge are scheduled **on the phone** with `flutter_local_notifications`; there is no Firebase/FCM and no push server. A WorkManager task refreshes them about every 15 minutes when online. Settings: Profile > Notifications (two toggles; a "send a test notification" button in debug builds). Delivery is inexact (may drift a few minutes) because the app does not request the exact-alarm permission. Device test steps: `qa/MANUAL_DEVICE_TEST.md` section 13.

## Salon app

`salon/` is the salon-side Android app (`com.tokenburners.trim.salon`, label "Trim Salon", min SDK 24). Flutter 3.47 / Dart 3.13, GetX. Used at the salon counter by owners and staff for the daily queue, QR check-in, walk-ins, billing and setup. It is an independent project: no shared package with `customer/`; the only coupling is the REST contract in the platform spec (section 6).

### What it does
Login (staff or owner, `client: salon_app`, salon switcher when there are several memberships), permission-aware home (today's queue grouped by staff, next-up card), QR scanner with manual-code fallback and unmistakable result screens (checked in / already checked in / wrong salon / outside window / invalid QR) with haptics, walk-in booking from the availability endpoint, day view + booking detail (reschedule with optimistic `version` lock, cancel, no-show, complete), quick bill (services/custom items, discount, split payments across the salon's enabled methods, idempotency key, PDF share sheet), bills history + void, services and prices (from templates or custom), staff (add with temp password, role change, deactivate/reactivate, per-staff services, plan-limit message), roles (view; editor only on Pro), payment methods + UPI id, salon profile / logo / opening hours / closures, reviews + replies, basic analytics, subscription status banner and read-only mode, account (change password, sign out).

### Legal
More, Account and settings, About and legal opens the Privacy Policy, Terms of Use and Cookies Notice on tokenburners.co.in in the external browser (constants in `lib/core/config.dart`). A TokenBurners product.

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
