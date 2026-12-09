# Architecture — Salon App

> Full design rationale and contract reconciliation: `../docs/Architecture.md` (Salon app section).

## Folder structure

```
lib/
├── main.dart                       Entry point
├── app.dart                        AppDeps — DI, mock/real swap, GetMaterialApp
├── controllers/
│   ├── base.dart                   Loadable mixin, WithController widget
│   ├── session_controller.dart     Auth state, salon switch, permissions
│   ├── settings_controllers.dart   Profile, hours, closures, payment methods, account
│   ├── bookings_controller.dart    Day-view bookings
│   ├── walkin_controller.dart      Walk-in creation
│   ├── scan_controller.dart        QR check-in logic
│   ├── bill_controller.dart        Invoice creation (idempotency-key aware)
│   ├── bill_calc.dart              Pure bill calculation (totals, splits, discounts)
│   ├── bills_controller.dart       Invoice list + void
│   ├── services_controller.dart    Service CRUD
│   ├── staff_controller.dart       Staff + roles management
│   └── availability_gate.dart      10s debounce on slot queries
├── core/
│   ├── api_client.dart             Dio wrapper — auth, 401 refresh, 429 retry
│   ├── config.dart                 API_BASE_URL, legal URLs, website URL
│   ├── errors.dart                 ApiException, error mapping
│   ├── format.dart                 Currency, date, time formatters
│   ├── permissions.dart            Access class — permission + read-only checks
│   ├── qr.dart                     QR token parsing/validation
│   └── token_store.dart            flutter_secure_storage for JWT
├── data/
│   ├── models.dart                 All DTOs
│   ├── repository.dart             Abstract TrimRepository interface
│   ├── api_repository.dart         Real API implementation (Dio)
│   └── mock_repository.dart        In-memory fixtures (USE_MOCK=true)
├── services/
│   ├── bill_pdf.dart               PDF generation (pdf + printing)
│   └── image_service.dart          Image pick + compress to ≤200 KB
├── theme/
│   └── tokens.dart                 Brand-kit copy (palette, type, spacing)
└── ui/
    ├── auth_pages.dart             Boot (splash), login, change password
    ├── shell_page.dart             Bottom nav (Today, Scan, Bills, More)
    ├── booking_pages.dart          Day view, walk-in creation
    ├── scan_page.dart              QR scanner + manual entry
    ├── billing_pages.dart          Invoice creation, list, detail, void
    ├── manage_pages.dart           Services, staff, roles, profile, hours,
    │                               closures, payments, reviews, customers,
    │                               analytics, subscription, settings, about
    ├── scope.dart                  Scoped controller lifecycle (per salon)
    └── widgets.dart                Shared components (MediaAvatar, LoadView, etc.)
```

## Key patterns

- **State management:** GetX controllers with `Loadable` mixin (`runLoad` → loading/ready/error)
- **Data layer:** `TrimRepository` interface → `ApiRepository` or `MockRepository`. Controllers never touch HTTP.
- **DI:** `AppDeps.init()` in `app.dart`. `USE_MOCK=true` swaps to `MockRepository`.
- **Scoped controllers:** `ui/scope.dart` manages per-salon tab controllers — reset on salon switch/logout.
- **Page controllers:** `WithController<T>` creates/disposes a controller with the page lifecycle.
- **Permissions:** `SessionController.access` (the `Access` class) combines role permissions + subscription status. UI hides actions; server stays authoritative.
- **Read-only mode:** Subscription halted/expired/cancelled disables writes but allows viewing and status changes.
- **Auth flow:** `ApiClient` handles 401 → one shared refresh → retry → logout on failure.
- **Idempotency:** `BillController` generates a new key when body changes, reuses on retry.

## Dependencies (key ones)

| Package | Purpose |
|---|---|
| `get` | State, DI, navigation |
| `dio` | HTTP client |
| `flutter_secure_storage` | JWT token storage |
| `mobile_scanner` | QR check-in |
| `pdf` + `printing` | Invoice PDF generation |
| `image_picker` + `flutter_image_compress` | Avatar/logo upload |
| `fl_chart` | Analytics charts |
| `intl` | Date/currency formatting |
| `url_launcher` | External links (website, legal) |
