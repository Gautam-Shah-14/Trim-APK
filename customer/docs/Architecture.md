# Architecture — Customer App

> Full design rationale and contract reconciliation: `../docs/Architecture.md` (Customer app section).

## Folder structure

```
lib/
├── main.dart                     Entry point
├── app/
│   ├── config.dart               API_BASE_URL, legal URLs, feature flags
│   ├── deps.dart                 DI — registers remote or mock repos
│   ├── routes.dart               Named routes (GetX)
│   ├── theme.dart                Light/dark ThemeData from tokens
│   └── tokens.dart               Brand-kit copy (palette, spacing, type)
├── core/
│   ├── api_client.dart           Dio wrapper — auth, 401 refresh, 429 retry
│   ├── api_exception.dart        Typed errors with reason codes
│   ├── token_store.dart          flutter_secure_storage for JWT
│   └── validators.dart           Phone/email input validation
├── data/
│   ├── models.dart               All DTOs (User, Salon, Booking, etc.)
│   ├── repositories.dart         Abstract interfaces
│   ├── remote_repositories.dart  Real API implementations (Dio)
│   └── mock_repositories.dart    In-memory fixtures (USE_MOCK=true)
├── features/
│   ├── auth/                     Login, signup, email OTP, MFA
│   ├── booking/                  Flow (hold→confirm), list, ticket
│   ├── home/                     Explore (salon list), shell (bottom nav)
│   ├── profile/                  Profile, about, MFA setup, delete account
│   ├── salon/                    Salon detail page
│   ├── splash/                   Splash, onboarding
│   └── studio/                   Style Studio (face analysis, hairstyles)
├── notifications/                Local notifications + WorkManager sync
├── services/                     Location, gallery, MediaPipe face analysis
├── studio/                       Face shape classifier (pure Dart)
└── widgets/                      Shared UI components
```

## Key patterns

- **State management:** GetX controllers with `ViewState` enum (loading/ready/empty/error)
- **Data layer:** Abstract `Repository` interfaces → `RemoteXxxRepository` (Dio) or `MockXxxRepository`. Controllers never touch HTTP.
- **DI:** `Deps.init()` wires everything. `USE_MOCK=true` swaps all repos to mocks.
- **Navigation:** Named routes in `routes.dart`, `Get.toNamed()` / `Get.offAllNamed()`
- **Auth flow:** `ApiClient` handles 401 → one shared refresh → retry once → logout on failure
- **Face analysis:** On-device only. `MediaPipeFaceAnalysisService` → Kotlin method channel → `QualityGate` → `FaceShapeClassifier`
- **Notifications:** Pure-Dart `NotificationPlanner` → `NotificationReconciler` → `flutter_local_notifications`. WorkManager background sync.

## Dependencies (key ones)

| Package | Purpose |
|---|---|
| `get` | State, DI, navigation |
| `dio` | HTTP client |
| `flutter_secure_storage` | JWT token storage |
| `camera` | Camera preview (Style Studio) |
| `flutter_local_notifications` | Booking reminders |
| `workmanager` | Background sync |
| `google_fonts` | Plus Jakarta Sans + Inter |
| `gal` | Save look images to gallery |
| `shared_preferences` | Hairstyle cache, notification prefs |
