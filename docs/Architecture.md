# Architecture - Trim APK

## Customer app

Details for the customer app. Source of truth for behaviour is the platform spec (sections 6 and 8).

### Layers
```
pages (features/*)  ->  controllers (GetX, UI state only)  ->  repository interfaces (data/repositories.dart)
                                                                  RemoteXxxRepository (dio ApiClient) | MockXxxRepository (MockBackend)
services/ (location, photos, gallery, ML Kit, url)      studio/face_shape.dart (pure Dart)
```
- **Swap.** `Deps.init()` registers either remote or mock repositories (`USE_MOCK`). Controllers and widgets only see interfaces. Tests construct controllers with the mock repositories or fakes.
- **Auth/HTTP.** `ApiClient` unwraps `{data}`, maps `{error:{code,message,details}}` to `ApiException`, sends `Idempotency-Key` where given, and on 401 runs ONE shared refresh (`/auth/refresh`, rotating token), retries the request once, and on a rejected refresh clears tokens and routes to login. Tokens in `flutter_secure_storage`.
- **Booking flow.** `BookingFlowController`: services -> staff (only staff offering all selected services, or "any") -> slots -> `POST /bookings/hold` (new idempotency key per slot attempt) -> countdown (`holdExpiresAt - clock`, 1 s timer; `tick()` is public and the clock injectable for tests) -> `confirm`. `SLOT_TAKEN`: message, selection cleared, slots reloaded. `HOLD_EXPIRED` or local expiry: phase `expired`, "Choose another time". Leaving while held releases the hold (best-effort cancel).
- **Style Studio.** Photo (re-encoded upright, no EXIF) -> `MlKitFaceAnalysisService` (ML Kit **Face Mesh**, 468 points; plus mean luminance from a 64 px decode) -> `QualityGate` (one face, yaw by nose offset, roll by eye line, size, framing, lighting) -> `FaceShapeClassifier`. Ratios: length/cheek width, forehead/cheek, jaw/cheek, mean jaw-corner angle. Each shape has a prototype in that 4-D space; scores are Gaussians of the weighted distance, normalised to sum 1; confidence = top score. Prototypes are heuristic and were calibrated against synthetic fixtures (`test/face_shape_test.dart`), NOT against a labelled real-face dataset; the UI always offers a manual override and a "suggestion, not a guarantee" notice. Choice of Face Mesh over Face Detection landmarks: the mesh gives forehead, cheek and jaw-corner points that the ratios need; plain face-detection landmarks (eyes, nose, mouth, cheeks) do not.
- **Hairstyles.** `GET /hairstyles?faceShape=&audience=` -> cached response (shared_preferences) -> bundled JSON (55 styles). Men/women filters also include unisex styles (two requests merged).
- **Save look.** `LookCard` in a `RepaintBoundary` -> PNG at 3x (1080x1350) -> `gal` (asks for access) into the "Trim" album. **Book this style**: `HomeController.filterByStyle` sets `q` to the first mapped service name and filters returned salons by `serviceNames` when the API supplies them.
- **Media.** `MediaImage` loads `GET /media/:id` through `MediaRepository` with a small in-memory cache; lists only carry ids.
- **Theme.** `app/tokens.dart` is copied from `brand-kit/tokens.dart` (palette, spacing, radius, motion, type); `app/theme.dart` builds light/dark ThemeData from it with Plus Jakarta Sans + Inter via `google_fonts` (divergence: the kit's own TrimTheme expects bundled font families; FilledButton with 52 px height and 12 px radius for large tap targets).

### Decisions (spec gaps, smallest sensible call)
- Sign-up takes one "phone or email" field (`@` decides). Bare 10-digit numbers are normalised to `+91`. `POST /auth/register` returns the same `AuthResult` as login (tokens + user), so the app stores the tokens directly.
- Response shapes were reconciled against `Trim-BE/openapi.yaml` and the BE DTOs (see below).
- Manual city (when location is denied) maps to fixed city-centre coordinates sent as `lat/lng`, because the contract has no `city` filter.
- "Book this style" uses the hairstyle's `serviceTemplateIds` with `GET /discover/salons?templateId=` (union of up to 3 templates). The bundled offline catalog only has service names, so offline/mock mode falls back to `q` + client-side name filtering.
- Times are shown in the device time zone (salon timezone is not in the contract payloads); fine for India-only v1.
- Held bookings are released with `POST /bookings/:id/cancel` (body `{}`, the API requires one) when the user backs out; if the server rejects it, the hold expires after 5 min.

### Contract reconciliation (against openapi.yaml, round 2)
- `/auth/register` returns tokens (201 AuthResult); `/auth/login` and register send `client: customer_app`. `GET /me` returns `{user, memberships}` (a bare user object is tolerated).
- Salon list item: `ratingAvg`, `ratingCount`, `startingPricePaise`, `categories`, `distanceKm`, `logoMediaId` (no `serviceNames`/photos). Salon detail adds `reviewCount`, `cancelCutoffMin`, `photoMediaIds`, `hours`, `services`, `staff[].serviceIds`. Pg numerics may arrive as strings and are parsed leniently.
- Booking: `hasReview` (not `reviewed`), `items[]{serviceId,name,durationMin,pricePaise}`, `createdAt`, `cancelledReason`, `qrToken` only while confirmed. Hairstyle: `serviceTemplateIds`; `audience=men|women` already includes unisex server-side (one request).
- Error envelope has an optional top-level `reason` (e.g. CANCEL_CUTOFF, QR_OUTDATED); exposed as `ApiException.reason`.

### Scale behaviour (spec section 11.11)
- **429.** `ApiClient` retries GETs up to 2 times on 429, waiting `Retry-After` (or 0.5 s * 2^n) plus up to 400 ms jitter, capped at 8 s. Writes are never retried; the user sees "Too many requests. Please wait N seconds and try again."
- **SLOT_TAKEN alternatives.** `error.details.alternatives[{staffId,startsAt,endsAt}]` become one-tap chips ("Free right now"); tapping one holds it immediately. Without alternatives the slot list is refetched. Absence of the field is tolerated.
- **Availability polling.** Automatic loads (step entry, app resume) are skipped when the same query was loaded less than 10 s ago (`BookingFlowController.minRefreshGap`); explicit gestures (pull-to-refresh, retry, date change) force a load. There is no timer-based polling.
- **Hold countdown** uses the server `holdExpiresAt`; the device/server clock skew is estimated from the booking's server `createdAt` at hold time.
- **Caps.** Error reasons that look like hold/booking limits (`*HOLD*` / `*BOOKING*` with CAP|LIMIT|MAX|TOO_MANY) get plain wording; the exact reason codes are not in the OpenAPI yet, so this is pattern-based. `If-None-Match` is not sent (not implemented).

### Legal
Privacy Policy, Terms of Use and Cookies Notice are TokenBurners pages, linked from one constant block in `lib/app/config.dart` (`AppConfig.privacyUrl/termsUrl/cookiesUrl`) and opened in the external browser from Sign-up, Profile > Legal and About. Short Trim notices (AI suggestion, payments, review guidelines, refund) open from `WEBSITE_URL/legal/<slug>`. The in-app face-photo privacy copy stays. About says only "A TokenBurners product"; no individual or legal-form wording appears.
- Launcher icon from `brand-kit/app-icon` (adaptive foreground/background/monochrome via flutter_launcher_icons).

### Local notifications (no Firebase/FCM, no push server)
```
BookingsController.onChanged / background WorkManager task (GET /bookings)
   -> NotificationService (prefs + promo history in shared_preferences)
   -> NotificationPlanner.plan(...)   pure Dart, injected clock + salon zone
   -> NotificationReconciler          cancel stale ids, schedule new/changed (fingerprint), idempotent
   -> LocalNotificationScheduler      flutter_local_notifications + timezone, inexactAllowWhileIdle
```
- **Rules** (`lib/notifications/notification_planner.dart`): morning-of at 08:00 salon time when the booking starts at or after 10:30; 2 hours before start; review prompt 2 h after the end of a completed, unreviewed visit; "Time for a fresh trim?" 28 days after the last completed visit plus one follow-up 7 days later, only 09:00-20:00, never with an upcoming confirmed booking, at most 1 per 7 days and 3 per 30 days (history = promo times that have passed). Past times are skipped; cancelled/no-show/expired/held bookings produce nothing.
- **Ids** are FNV-1a of `bookingId|kind`, so a reschedule replaces the same notifications and running the reconcile twice changes nothing.
- **Triggers**: every change to the bookings list (load on app open and on resume, confirm, cancel, review), prefs change, and a WorkManager periodic task (15 min, network required) that calls `GET /bookings` with the stored session. Logout and account deletion cancel everything and the background task.
- **Prefs**: `bookingReminders` (morning, 2 h and review prompts) and `offers` (nudges), both default on, stored locally.
- **Permission**: POST_NOTIFICATIONS is requested only after the first confirmed booking, behind a short rationale sheet, once. If denied, Profile > Notifications shows a quiet hint with an Allow button.
- **Template**: channels "Booking reminders" (high) and "Offers and suggestions" (default); small icon `ic_stat_trim` (white brand-kit pin, mdpi-xxxhdpi), accent #FFB808, large icon = colour pin, BigTextStyle, sub-text "Trim", one action button (View ticket / Rate visit / Book now). Payloads `ticket:<id>`, `review:<id>`, `book` open the ticket page (which has "Rate visit" for completed visits) or Explore, also from a cold start (launch details are kept until the signed-in shell is visible).
- **Android manifest**: POST_NOTIFICATIONS (Android 13+ runtime permission) and RECEIVE_BOOT_COMPLETED (the plugin's boot receiver re-creates scheduled reminders after a reboot). VIBRATE, FOREGROUND_SERVICE and FOREGROUND_SERVICE_SHORT_SERVICE that the plugins would merge in are removed with `tools:node="remove"` (no vibration patterns, no long-running workers). WorkManager itself still merges WAKE_LOCK and ACCESS_NETWORK_STATE (needed for its scheduling and the network constraint). No SCHEDULE_EXACT_ALARM / USE_EXACT_ALARM: delivery may drift a few minutes. Core library desugaring is enabled and compileSdk is 37 (both required by flutter_local_notifications 23 / androidx.core 1.19; AGP 9.1 warns that 36 is its recommended maximum, the build succeeds). targetSdk and minSdk are unchanged.

### Decisions (notifications)
- Bookings carry no time zone in the current API, so the salon zone defaults to Asia/Kolkata (a booking `timezone` field is used if the API ever adds one). The planner uses fixed offsets; Indian time has no DST.
- Review prompts follow the "Booking reminders" toggle and channel; only the nudges are "offers".
- A review prompt or nudge whose time has already passed is not sent late.
- The 2-hour copy says "Tap to open your ticket." instead of "...and directions": the app has no directions screen yet.
- "Rate visit" opens the ticket page (with a Rate visit button) rather than a separate review screen.

## Salon app

### Layers
```
ui/ (pages, widgets)  ->  controllers/ (GetX, UI state)  ->  data/TrimRepository  ->  ApiRepository (dio) | MockRepository
                                                                   core/ (ApiClient, TokenStore, Access, formatting)
```
- **Repository swap.** `AppDeps.init()` (lib/app.dart) wires `TrimRepository`: `ApiRepository` by default, `MockRepository` when `--dart-define=USE_MOCK=true`. Tests inject fakes. Controllers never touch HTTP.
- **Auth.** `ApiClient` adds the bearer token; `AuthInterceptor` handles 401 with ONE shared in-flight refresh (`/auth/refresh`, rotating refresh token), retries the request once, and on refresh failure clears tokens and signals `SessionController.onSessionExpired` (back to login). Tokens live in `flutter_secure_storage`.
- **Permissions.** Login returns `memberships[].permissions`. `SessionController.access` (`core/permissions.dart`, `Access`) combines that list with the subscription read-only flag. UI hides/disables actions with `Access`; the server stays authoritative, and every write goes through `session.fail(e)` so a 403 `FORBIDDEN` / `SUBSCRIPTION_INACTIVE` / `PLAN_LIMIT` becomes a friendly message (and refreshes the read-only flag).
- **Read-only mode.** Subscription `halted|expired|cancelled`: new bookings, bills, service/staff/settings edits are disabled with an explanation and a website link. Check-in, viewing, and status changes of existing bookings stay enabled (spec section 4).
- **Scoped controllers.** `ui/scope.dart` holds per-salon tab controllers (reset on salon switch/logout so nothing leaks between salons); page controllers use `WithController` (created and deleted with the page).
- **Lists.** `Loadable` mixin: skeleton while loading, error + Retry when nothing is cached, and a "showing saved data" strip when a refresh fails with data on screen. This is stale-while-error in memory, not an on-disk offline cache.
- **Billing.** `BillCalc` (pure) validates totals, discount and split payments; `BillController` keeps an idempotency key per request body (same body on retry reuses it, an edited body gets a new one, avoiding 422 "same key, different body"). Methods offered are only the salon's enabled ones. PDF via `pdf` + `printing`.
- **Check-in.** `ScanController` pre-checks the QR locally (well-formed token, salon id in payload) then calls `POST /salons/:id/checkin`; `mapCheckinError` maps the response to `ScanOutcome`.
- **Media.** `image_picker` + `flutter_image_compress` shrink to <= 200 KB JPEG, base64 to `POST /media`; lists only carry media ids and images load from `GET /media/:id`.

### Contract reconciliation (against Trim-BE/openapi.yaml, round 2)
Paths, request bodies and query params now match openapi.yaml (checked for login, refresh, change-password, /me, media, salon profile, hours, closures, services, staff, roles, bookings incl. PATCH reschedule with version, check-in, invoices, payment methods, reviews, analytics summary, subscription). Remaining notes:
- Response schemas for most entities are loose in openapi (additionalProperties), so models are parsed leniently. `/me` is read as `{user, memberships}` or the user fields plus `memberships`; if it cannot be read, a stored session sends the user back to login.
- `Membership` carries `readOnly`, `subscriptionStatus`, `planCode`, `staffId`. `GET /subscription` is owner-only, so non-owners get a subscription built from their membership (the read-only banner still works; limits are coarse hints).
- `User.mustChangePassword` (temp-password staff): the app opens Change password once after sign-in.
- Logout sends no body (the session comes from the access token). Invoices and walk-in bookings send `Idempotency-Key`.
- Salon PATCH sends `billFooter` only when it changed (it needs the Pro bill_templates entitlement) and sends null for emptied nullable fields.
- Pagination cursor: `meta.nextCursor`. Staff phone is normalised to +91 E.164 for 10-digit input.
- Not in openapi, so skipped: async analytics export `202 {jobId}` (only `export.csv` exists and the app does not use it), `If-None-Match` on GETs (not implemented), rate-limit headers other than `Retry-After`.

### Spec 11.11 client behaviour
- 429: `RateLimitInterceptor` retries up to 3 times, delay = `Retry-After` (capped at 20 s) or 0.5/1/2 s, plus up to 0.4 s jitter; then surfaces RATE_LIMITED with a friendly message.
- 409 SLOT_TAKEN: walk-in booking shows `details.alternatives` as tappable times (reschedule swaps its slot list); without alternatives it force-refreshes availability.
- Availability is requested at most once per 10 s for the same query (`AvailabilityGate`); conflicts force a refresh.

### Other decisions
- The manual check-in fallback accepts the full QR token text (the spec defines no short code); the screen says so.
- PDF bills use "Rs." (PDF core fonts lack the rupee glyph) and Latin text only; they are plain receipts, not GST tax invoices.
- Legal links (Privacy Policy, Terms of Use, Cookies Notice) are constants in `core/config.dart` and open in the external browser from More, Account and settings, About and legal. Copy says "A TokenBurners product".
- Launcher icon is `brand-kit/salon-app`; theme is `brand-kit/tokens.dart`. Fonts ship as variable TTFs. Android namespace `com.tokenburners.trim_salon`, applicationId `com.tokenburners.trim.salon`.
