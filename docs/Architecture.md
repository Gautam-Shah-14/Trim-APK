# Architecture - Trim APK

## Customer app

_(Maintained by the customer app work.)_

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

### Decisions (spec gaps, smallest sensible call)
- `/me` is assumed to return `{user, memberships[]}` (or the user fields with `memberships`) so a stored session can restore permissions on app start.
- Subscription payload parsed leniently: `{plan:{code,...}|planCode, status, trialEndsAt, currentPeriodEnd, limits:{maxStaff,customRoles,analyticsLevel,csvExport}|plan limits, usage:{staff}}`.
- Pagination cursor read from `meta.nextCursor`.
- Reschedule is `PATCH /salons/:id/bookings/:bookingId` with `{startsAt, staffId?, version}`; no-show and cancel are `POST .../no-show` and `.../cancel`.
- Hours `PUT /salons/:id/hours` body `{hours:[{weekday,opens,closes,isClosed}]}`; closures at `/salons/:id/closures`; payment methods `PUT .../payment-methods` body `{methods:[{code,label,isEnabled,upiId}]}`; review reply body `{replyText}`; change password body `{currentPassword,newPassword}`.
- The manual check-in fallback accepts the full QR token (paste or type) because the spec defines no short code.
- PDF bills use "Rs." (PDF core fonts lack the rupee glyph) and Latin text; they are plain receipts, not GST tax invoices.
- Launcher icon is `brand-kit/salon-app` (pin plus scissors badge); theme is `brand-kit/tokens.dart` (including `TrimRadius.lg` 16 for cards and sheets). Fonts Plus Jakarta Sans and Inter ship as variable TTFs in `assets/fonts`.
- Android namespace is `com.tokenburners.trim_salon` (from `flutter create`); `applicationId` is `com.tokenburners.trim.salon`.
