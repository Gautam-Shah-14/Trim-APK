import 'package:get/get.dart';

import '../core/errors.dart';
import '../core/permissions.dart';
import '../core/token_store.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'base.dart';

class Routes {
  static const boot = '/';
  static const login = '/login';
  static const switcher = '/switcher';
  static const shell = '/shell';
}

/// Auth + active-salon context. Holds the permission list from login and the
/// subscription state that drives the read-only mode.
class SessionController extends GetxController {
  SessionController(this.repo, this.tokens, {void Function(String route)? navigate, this.onReset})
      : navigate = navigate ?? ((r) => Get.offAllNamed(r));

  final TrimRepository repo;
  final TokenStore tokens;
  final void Function(String route) navigate;

  /// Drops per-salon scoped controllers (set by the UI layer) on switch/logout.
  void Function()? onReset;

  final user = Rxn<AppUser>();
  final memberships = <Membership>[].obs;
  final active = Rxn<Membership>();
  final subscription = Rxn<Subscription>();
  final salon = Rxn<SalonProfile>();
  final loggingIn = false.obs;
  final loginError = RxnString();
  final booting = true.obs;

  /// Account still uses a temporary password: the UI asks for a new one once.
  final mustChangePassword = false.obs;

  String get salonId => active.value?.salonId ?? '';

  Access get access {
    final m = active.value;
    if (m == null) return Access.none;
    return Access(m.permissions.toSet(), readOnly: subscription.value?.isReadOnly ?? false);
  }

  bool get readOnly => subscription.value?.isReadOnly ?? false;

  /// Called on app start.
  Future<void> boot() async {
    try {
      final info = await repo.restoreSession();
      if (info == null) {
        navigate(Routes.login);
      } else {
        user.value = info.user;
        mustChangePassword.value = info.user.mustChangePassword;
        await _afterAuth(info.memberships, restoreSalon: true);
      }
    } on ApiException catch (e) {
      if (!e.isNetwork) {
        navigate(Routes.login);
        return;
      }
      final cached = await repo.restoreCachedSession();
      if (cached == null) {
        navigate(Routes.login);
      } else {
        user.value = cached.user;
        mustChangePassword.value = cached.user.mustChangePassword;
        await _afterAuth(cached.memberships, restoreSalon: true);
      }
    } finally {
      booting.value = false;
    }
  }

  Future<bool> login(String identifier, String password) async {
    loggingIn.value = true;
    loginError.value = null;
    try {
      final r = await repo.login(identifier.trim(), password, deviceLabel: 'Salon app (Android)');
      user.value = r.user;
      mustChangePassword.value = r.user.mustChangePassword;
      if (r.memberships.isEmpty) {
        loginError.value = 'This account is not linked to any salon.';
        await repo.logout();
        return false;
      }
      await _afterAuth(r.memberships);
      return true;
    } catch (e) {
      loginError.value = e is ApiException && e.status == 401
          ? 'Wrong phone/email or password.'
          : errorText(e);
      return false;
    } finally {
      loggingIn.value = false;
    }
  }

  Future<void> _afterAuth(List<Membership> list, {bool restoreSalon = false}) async {
    memberships.assignAll(list);
    Membership? pick;
    if (list.length == 1) {
      pick = list.first;
    } else if (restoreSalon) {
      final saved = await tokens.readSalonId();
      pick = list.where((m) => m.salonId == saved).firstOrNull;
    }
    if (pick == null) {
      navigate(Routes.switcher);
    } else {
      await selectSalon(pick, navigateToShell: true);
    }
  }

  Future<void> selectSalon(Membership m, {bool navigateToShell = true}) async {
    onReset?.call();
    active.value = m;
    await tokens.saveSalonId(m.salonId);
    subscription.value = null;
    salon.value = null;
    await refreshContext();
    if (navigateToShell) navigate(Routes.shell);
  }

  /// Reload subscription + salon profile (read-only flag, banner, name).
  Future<void> refreshContext() async {
    if (salonId.isEmpty) return;
    try {
      subscription.value = await repo.subscription(salonId);
    } catch (e) {
      // GET /subscription is owner-only: non-owners fall back to the login
      // membership (readOnly / subscriptionStatus / planCode).
      final m = active.value;
      if (m != null && (subscription.value == null || (e is ApiException && e.isForbidden))) {
        subscription.value = Subscription.fromMembership(m);
      }
    }
    try {
      salon.value = await repo.getSalon(salonId);
    } catch (_) {}
    active.refresh();
  }

  /// Central handler for errors from write actions. Returns user-facing text
  /// and refreshes state when the server says the plan is inactive.
  String handle(Object e) {
    if (e is ApiException && e.isSubscriptionInactive) {
      refreshContext();
    }
    return errorText(e);
  }

  void fail(Object e) => UiFeedback.error(handle(e));

  Future<void> logout() async {
    try {
      await repo.logout();
    } catch (_) {}
    onReset?.call();
    await tokens.clear();
    await tokens.saveSalonId(null);
    await tokens.saveCachedSession(null);
    user.value = null;
    active.value = null;
    memberships.clear();
    subscription.value = null;
    navigate(Routes.login);
  }

  /// Wired to the API client: refresh token rejected -> back to login.
  void onSessionExpired() {
    if (user.value == null && active.value == null) return;
    onReset?.call();
    tokens.saveCachedSession(null);
    user.value = null;
    active.value = null;
    memberships.clear();
    UiFeedback.error('Your session expired. Please sign in again.');
    navigate(Routes.login);
  }
}
