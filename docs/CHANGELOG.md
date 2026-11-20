# Changelog

All notable changes, Keep a Changelog format.

## Customer app

### Unreleased
#### Added (auth hardening)
- Email OTP verification flow during signup: sends a 6-digit code, verifies it, then registers with `emailVerificationToken`.
- MFA challenge screen on login: 6-digit TOTP code or 8-character backup code entry when the server returns `mfaRequired`.
- MFA setup and disable in Profile > Security: QR code display, manual secret, verify-setup with backup code reveal, disable with current TOTP code.
- Repository contract additions: `sendOtp`, `verifyOtp`, `mfaChallenge`, `mfaSetup`, `mfaVerifySetup`, `mfaDisable`; mock implementations accept code "123456".
- Play Store Data Safety documentation (`docs/play-store-data-safety.md`).
#### Added (notifications)
- Local notifications without Firebase: morning-of and 2-hours-before reminders, review prompt after a completed visit, "Time for a fresh trim?" nudge with follow-up, quiet hours and frequency caps. Pure-Dart planner with stable ids, idempotent reconcile, WorkManager 15-minute background sync, logout clears all.
- Trim notification template: two channels, white pin status-bar icon, amber accent, action buttons that deep-link to the ticket or Explore (also from a cold start).
- Profile > Notifications (booking reminders / offers toggles, permission status, debug test button); permission requested after the first confirmed booking behind a rationale sheet.
- Android: POST_NOTIFICATIONS and RECEIVE_BOOT_COMPLETED; plugin-merged VIBRATE / FOREGROUND_SERVICE* removed; core library desugaring enabled; compileSdk raised to 37 (flutter_local_notifications 23 / androidx.core 1.19 require it; targetSdk and minSdk unchanged).
#### Changed
- Reconciled with `Trim-BE/openapi.yaml`: register returns tokens, `/me` is `{user, memberships}`, salon list fields (`ratingAvg`, `ratingCount`, `startingPricePaise`), booking `hasReview`, cancel sends a body, hairstyles use `serviceTemplateIds`, "Book this style" filters with `templateId`.
- Legal screen, sign-up consent text and About link directly to the TokenBurners Privacy Policy, Terms of Use and Cookies Notice (single config constant, external browser). Removed any individual's name and legal-form wording; About says "A TokenBurners product".
#### Added (spec 11.11 contract changes)
- 429 handling with `Retry-After` + jittered, bounded backoff for GETs and a friendly message for writes.
- 409 `SLOT_TAKEN` alternatives offered as one-tap chips (tolerated when absent).
- No automatic availability refetch more often than every 10 s; refresh on app resume; hold countdown corrected for server clock skew; clear messages for hold/booking cap errors.
- Replaced the generated Flutter starter README with customer-app setup, configuration, feature and verification guidance.

### 0.1.0 - 2026-11-01
#### Added
- New Flutter project `customer/` (`com.tokenburners.trim`, "Trim", min SDK 24): GetX, dio client with single-flight refresh-on-401, secure token storage.
- Onboarding, sign-up/login, Explore with location and manual-city fallback, salon detail, booking flow with 5-minute hold countdown and 409 `SLOT_TAKEN` / `HOLD_EXPIRED` handling, QR ticket with brightness boost, My bookings with cancel and review, Profile (avatar, password, theme, delete account), Legal links, About.
- Style Studio: on-device face mesh (ML Kit), quality gate, pure-Dart `FaceShapeClassifier`, manual override, hairstyle suggestions from `/hairstyles` with cache and bundled 55-style fallback, share-card "Save look to gallery" (`gal`), "Book this style" deep link into discovery.
- Swappable repositories with `USE_MOCK` fixtures; `API_BASE_URL` / `WEBSITE_URL` defines; `.env.example` and `dart_defines.example.json`.
- Brand-kit tokens/theme (light + dark), Plus Jakarta Sans + Inter via google_fonts, adaptive launcher icons.
- Tests: classifier + quality gate over synthetic fixtures, API client refresh logic, repositories over a fake HTTP adapter, auth / booking flow (hold expiry, SLOT_TAKEN) / bookings / Style Studio controllers.


## Salon app

### Unreleased
- Replaced the generated Flutter starter README with salon-app setup, configuration, feature and verification guidance.
#### Changed (client contract, spec 11.11)
- Reconciled requests with `Trim-BE/openapi.yaml`: membership readOnly/subscriptionStatus/planCode/staffId used (non-owners no longer depend on the owner-only subscription endpoint), logout sends no body, salon PATCH sends billFooter only when changed, staff phone normalised to E.164, mustChangePassword prompts a password change.
- 429 handling with Retry-After and jittered backoff; availability throttled to one request per 10 s per query; SLOT_TAKEN shows server alternatives in walk-in booking (and reschedule).
- Manual check-in text now says the code is the text inside the customer's QR.
- Added an About and legal screen linking to the Privacy Policy, Terms of Use and Cookies Notice on tokenburners.co.in (external browser). Footer copy is "A TokenBurners product".
- Not done: async analytics export 202 {jobId} (not in openapi), If-None-Match on GETs.

### 0.1.0 - 2026-11-01
#### Added
- New Flutter project `salon/` (`com.tokenburners.trim.salon`, "Trim Salon", min SDK 24) with GetX, dio refresh-on-401 interceptor, secure token storage.
- Login with salon switcher, permission-aware home (queue by staff, next up), QR check-in with manual fallback and colour-coded result screens plus haptics, walk-in booking, day view and booking detail (reschedule with `version` lock, cancel, no-show, complete), quick bill with split payments / idempotency / PDF share, bills history and void, services and prices, staff and roles management, payment methods, salon profile with logo, hours and closures, reviews and replies, basic analytics, subscription banner and read-only mode, change password.
- Swappable repository layer with `USE_MOCK` fixtures; `API_BASE_URL` and `WEBSITE_URL` defines; `dart_defines.example.json` and `.env.example`.
- Brand: `brand-kit` tokens/theme (light + dark), Plus Jakarta Sans and Inter, salon launcher icon (pin with scissors badge).
- Tests for permission gating, scan-result mapping, bill totals and split payments, refresh-token interceptor, controllers against the mock repository, and a UI smoke test.
