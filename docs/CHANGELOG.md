# Changelog

All notable changes, Keep a Changelog format.

## Customer app

### Unreleased
#### Added
- Per-app `customer/docs/Architecture.md` and `customer/docs/KT_Guide.md` (previously only the shared `docs/` versions existed).
- **Style Studio real-time camera guide:** live camera preview with oval face overlay, real-time guidance text ("Move closer", "Look straight at the camera", etc.), auto-capture after 3 consecutive passing frames (~1.5s stability), manual shutter fallback. Replaces static photo upload as the primary Style Studio entry point; gallery and "I know my shape" flows unchanged.
- MediaPipe Face Landmarker `detectFromBytes` method channel for frame-by-frame JPEG analysis (Kotlin side).
- `camera` package (^0.11.1) dependency; `analyzeBytes` on `MediaPipeFaceAnalysisService` for byte-array face detection.
- App lifecycle handling for camera (pause/resume on background/foreground).
#### Changed
- Splash screen: white background with centered `lockup-light.png` (black text variant, visible on white).
- Style Studio intro: "Scan your face" is now the primary button (FilledButton); "Take a photo" demoted to OutlinedButton.
- `QualityGate.maxYawOffset` relaxed from 0.12 to 0.15 for more natural head positions during guided capture.
- Migrated face analysis service from ML Kit FaceMeshDetector to MediaPipe Face Landmarker via Kotlin method channel.
#### Fixed
- CameraX 1.5.x build: added `androidx.concurrent:concurrent-futures` transitive dependency for `camera_android_camerax` plugin compatibility.
#### Fixed
- Session expiry on Render free-tier cold-start: dedicated refresh Dio with 90 s timeout, retry once after 2 s on network failure before expiring.
- ML Kit face detection: added `google_mlkit_face_detection` as fallback when FaceMeshDetector returns nothing (model not yet downloaded via Play Services). FaceDetector is bundled and always works; synthesises approximate FaceLandmarks from sparse landmarks.
- MFA setup QR code: replaced server-side `qrDataUrl` (SVG base64 that `Image.memory` couldn't render) with client-side `qr_flutter` QR rendering from the `otpAuthUrl`. QR now always displays.
- Salon detail hides services that no staff member can perform (a staff with empty serviceIds is a generalist per spec). Prevents selecting unbookable services.
- Signup icon size and layout fix.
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
- Splash screen: white background with centred `lockup-dark.png` (was amber background with separate pin + wordmark).
- Signup flow: split into email-first with optional phone; icon size fix.
- Reconciled with `Trim-BE/openapi.yaml`: register returns tokens, `/me` is `{user, memberships}`, salon list fields (`ratingAvg`, `ratingCount`, `startingPricePaise`), booking `hasReview`, cancel sends a body, hairstyles use `serviceTemplateIds`, "Book this style" filters with `templateId`.
- Legal screen, sign-up consent text and About link directly to the TokenBurners Privacy Policy, Terms of Use and Cookies Notice (single config constant, external browser). Removed any individual's name and legal-form wording; About says "A TokenBurners product".
#### Added (signup)
- Signup split into email-first flow with optional phone number.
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
#### Added
- CRM customer list with visit history and spending.
- Per-app `salon/docs/Architecture.md` and `salon/docs/KT_Guide.md`.
- **Delete account** option in Settings (DPDP erasure right): confirmation dialog, calls `DELETE /me`, handles 409 SOLE_OWNER with server message.
#### Changed
- Splash screen: white background with centered `lockup-light.png` (black text variant, visible on white).
- App icon foreground scaled to 80% for visual parity with customer app icon size.
- App icon redesigned: cream/white pin on amber `#FFB808` background (was dark pin with scissors overlay). Generated via `flutter_launcher_icons`.
#### Fixed
- Session expiry on Render cold-start: refresh Dio timeout raised to 45 s, retry once after 2 s on network failure before expiring the session. Matches the customer app fix.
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
