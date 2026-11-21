# Trim-APK — Claude instructions
Workspace rules: `../CLAUDE.md`. Spec: `../Trim-BE/docs/superpowers/specs/2026-11-01-trim-platform-design.md` (§3 brand, §6 API, §8 client duties, §11.11 client-side contract changes).

- Two **independent** Flutter + GetX apps: `customer/` (`com.tokenburners.trim`) and `salon/` (`com.tokenburners.trim.salon`). No shared package; copy, don't link. Stay inside the app you are working on.
- Controllers hold UI state only; HTTP lives in repositories. Every repository has a mock (`--dart-define=USE_MOCK=true`).
- Config: only non-secret `--dart-define`s (`API_BASE_URL`, `USE_MOCK`, `WEBSITE_URL`). No secrets in the apps. Signing files, `google-services.json`, `.env` stay gitignored.
- Commands (run inside the app folder): `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build apk --debug`. Close other Gradle runs before building (concurrent Gradle runs lock build folders).
- Brand: tokens from `../brand-kit/tokens.dart`; amber only as a fill with ink text; use `amber-deep` for amber text on light.
- Permissions come from the login response and gate UI; still handle server 403. Handle 429 with `Retry-After` + jitter, and 409 `SLOT_TAKEN` alternatives (spec §11.11).
- Shared docs (`README.md`, `docs/*`) have per-app sections: edit only your section. Use `git add <paths>`, never `git add -A`.
