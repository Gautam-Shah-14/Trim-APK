import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../core/api_exception.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import '../../services/services.dart';

enum AuthStatus { unknown, signedOut, signedIn }

/// Session + auth UI state. All HTTP lives in [AuthRepository].
class AuthController extends GetxController {
  final AuthRepository repo;
  final KeyValueStore store;
  AuthController(this.repo, this.store);

  static AuthController get to => Get.find();

  final status = AuthStatus.unknown.obs;
  final user = Rxn<UserProfile>();
  final busy = false.obs;
  final error = RxnString();

  /// Server-reported field errors (VALIDATION_FAILED details).
  final fieldErrors = <String, String>{}.obs;

  /// Set by Deps: start background sync after sign-in, clear notifications on sign-out.
  Future<void> Function()? onSignedIn;
  Future<void> Function()? onSignedOut;

  void _signedIn() {
    status.value = AuthStatus.signedIn;
    onSignedIn?.call().catchError((_) {});
  }

  void _signedOut() {
    status.value = AuthStatus.signedOut;
    onSignedOut?.call().catchError((_) {});
  }

  bool get isSignedIn => status.value == AuthStatus.signedIn;

  /// Decides the first route: onboarding -> login -> home.
  Future<String> bootstrap() async {
    final seen = await store.read('onboarded') == '1';
    if (await repo.hasSession()) {
      try {
        user.value = await repo.me();
        _signedIn();
        return Routes.home;
      } on ApiException catch (e) {
        if (!e.isNetwork) {
          status.value = AuthStatus.signedOut;
          return seen ? Routes.login : Routes.onboarding;
        }
        // Offline start: trust the stored session; screens show their own errors.
        _signedIn();
        return Routes.home;
      }
    }
    status.value = AuthStatus.signedOut;
    return seen ? Routes.login : Routes.onboarding;
  }

  Future<void> markOnboarded() => store.write('onboarded', '1');

  void clearErrors() {
    error.value = null;
    fieldErrors.clear();
  }

  /// Pending MFA token when login requires a second factor.
  String? pendingMfaToken;

  Future<bool> login(String identifier, String password) => _run(() async {
        final id = Validators.looksLikeEmail(identifier.trim())
            ? identifier.trim()
            : (Validators.normalizePhone(identifier) ?? identifier.trim());
        final result = await repo.login(id, password);
        if (result.mfaRequired) {
          pendingMfaToken = result.mfaToken;
          // Caller checks pendingMfaToken to navigate to MFA screen.
          return;
        }
        user.value = result.user;
      });

  /// Complete MFA challenge after login.
  Future<bool> completeMfa({String? code, String? backupCode}) => _run(() async {
        final token = pendingMfaToken!;
        user.value = await repo.mfaChallenge(token, code: code, backupCode: backupCode);
        pendingMfaToken = null;
      });

  Future<bool> register(String fullName, String identifier, String password,
          {String? emailVerificationToken}) =>
      _run(() async {
        final id = identifier.trim();
        final isEmail = Validators.looksLikeEmail(id);
        user.value = await repo.register(
          fullName: fullName.trim(),
          email: isEmail ? id : null,
          phone: isEmail ? null : Validators.normalizePhone(id),
          password: password,
          emailVerificationToken: emailVerificationToken,
        );
      });

  Future<bool> _run(Future<void> Function() f) async {
    clearErrors();
    busy.value = true;
    try {
      await f();
      // MFA login sets pendingMfaToken without signing in yet.
      if (pendingMfaToken == null) _signedIn();
      return true;
    } on ApiException catch (e) {
      error.value = e.message;
      for (final d in e.details) {
        fieldErrors[d.field] = d.issue;
      }
      return false;
    } finally {
      busy.value = false;
    }
  }

  Future<void> logout() async {
    await repo.logout();
    user.value = null;
    _signedOut();
    Get.offAllNamed(Routes.login);
  }

  Future<bool> deleteAccount() async {
    busy.value = true;
    try {
      await repo.deleteAccount();
      user.value = null;
      _signedOut();
      Get.offAllNamed(Routes.login);
      return true;
    } on ApiException catch (e) {
      error.value = e.message;
      return false;
    } finally {
      busy.value = false;
    }
  }

  /// Refresh token was rejected: back to login.
  void onSessionExpired() {
    if (status.value != AuthStatus.signedIn) return;
    user.value = null;
    _signedOut();
    Get.offAllNamed(Routes.login);
    Get.snackbar('Signed out', 'Your session expired. Please sign in again.');
  }
}
