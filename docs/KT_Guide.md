# KT Guide - Trim APK

## Customer app

_(Maintained by the customer app work.)_

## Salon app

### Run it
1. `cd Trim-APK/salon && flutter pub get`
2. No backend: `flutter run --dart-define=USE_MOCK=true`, sign in as `owner`, `stylist`, `expired`, ... (any 8+ char password). See the README for every scenario.
3. With the API: start Trim-BE on port 3000 and run on an emulator with the default `API_BASE_URL` (`http://10.0.2.2:3000/v1`); for a real phone pass your machine's LAN address.
4. Checks: `flutter analyze`, `flutter test`.

### Where things are
| Want to change | Look in |
|---|---|
| API paths / payload shapes | `lib/data/api_repository.dart`, models in `lib/data/models.dart` |
| A new screen's logic | a controller in `lib/controllers/`, then the page in `lib/ui/` |
| Who can do what | `lib/core/permissions.dart` (`Access`), gate in the page |
| Scan result states | `lib/controllers/scan_controller.dart` (`ScanOutcome`, `mapCheckinError`) and `scanStyle` in `lib/ui/scan_page.dart` |
| Bill rules | `lib/controllers/bill_calc.dart` |
| Theme/colours | `lib/theme/tokens.dart` (copy of `brand-kit/tokens.dart`; do not hand-edit, re-copy) |
| Demo data | `lib/data/mock_repository.dart` |

### Add a feature (example: a new salon-scoped list)
1. Add the method to `TrimRepository`, implement in `ApiRepository` and `MockRepository`.
2. Add a controller using `Loadable` (`runLoad`), register it in `ui/scope.dart` if it is a tab, otherwise create it with `WithController`.
3. Build the page with `LoadView` (skeleton / retry / stale banner). Gate buttons on `session.access`; route write errors through `session.fail(e)`.
4. Add a controller test using `signedIn('owner')` from `test/helpers/fixtures.dart`.

### Gotchas
- Permissions are only for hiding UI; never rely on them for security.
- `Access.canWrite` already folds in read-only mode; use the `can...` getters, not raw permission strings, for write actions.
- Idempotency keys must change when the request body changes (see `BillController`), otherwise the API returns 422.
- Slot times are UTC strings; the UI shows device-local time (assumes the device is in the salon's timezone).
- Debug builds allow cleartext HTTP (for `10.0.2.2`); release builds do not, so release needs an https `API_BASE_URL`.
- `flutter build apk` needs Android cmdline-tools and accepted licences (`flutter doctor`); not installed on every dev machine.
- Camera permission is requested by `mobile_scanner` on first scan; if denied the scanner shows a message and the manual code entry stays available.
- Never commit `dart_defines.json`, `.env`, signing keys.
