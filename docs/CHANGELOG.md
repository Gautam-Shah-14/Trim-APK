# Changelog

All notable changes, Keep a Changelog format.

## Customer app

_(Maintained by the customer app work.)_

## Salon app

### Unreleased
- Nothing yet.

### 0.1.0 - 2026-11-01
#### Added
- New Flutter project `salon/` (`com.tokenburners.trim.salon`, "Trim Salon", min SDK 24) with GetX, dio refresh-on-401 interceptor, secure token storage.
- Login with salon switcher, permission-aware home (queue by staff, next up), QR check-in with manual fallback and colour-coded result screens plus haptics, walk-in booking, day view and booking detail (reschedule with `version` lock, cancel, no-show, complete), quick bill with split payments / idempotency / PDF share, bills history and void, services and prices, staff and roles management, payment methods, salon profile with logo, hours and closures, reviews and replies, basic analytics, subscription banner and read-only mode, change password.
- Swappable repository layer with `USE_MOCK` fixtures; `API_BASE_URL` and `WEBSITE_URL` defines; `dart_defines.example.json` and `.env.example`.
- Brand: `brand-kit` tokens/theme (light + dark), Plus Jakarta Sans and Inter, salon launcher icon (pin with scissors badge).
- Tests for permission gating, scan-result mapping, bill totals and split payments, refresh-token interceptor, controllers against the mock repository, and a UI smoke test.
