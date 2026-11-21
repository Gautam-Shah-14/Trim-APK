import 'package:get/get.dart';

import '../core/errors.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'base.dart';
import 'session_controller.dart';

/// Which payment methods the salon accepts + UPI id.
class PaymentMethodsController extends GetxController with Loadable {
  PaymentMethodsController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final methods = <PaymentMethod>[].obs;
  final saving = false.obs;

  @override
  bool get hasData => methods.isNotEmpty;

  Future<void> load() => runLoad(() async {
        methods.assignAll(await repo.paymentMethods(session.salonId));
      });

  void toggle(int i, bool on) {
    methods[i] = methods[i].copyWith(isEnabled: on);
  }

  void setUpi(String id) {
    final i = methods.indexWhere((m) => m.code == 'upi');
    if (i >= 0) methods[i] = methods[i].copyWith(upiId: id.trim());
  }

  /// A UPI id looks like `name@bank`.
  static bool validUpi(String s) => RegExp(r'^[A-Za-z0-9.\-_]{2,}@[A-Za-z]{2,}$').hasMatch(s.trim());

  String? get error {
    if (!methods.any((m) => m.isEnabled)) return 'Enable at least one payment method.';
    final upi = methods.where((m) => m.code == 'upi' && m.isEnabled).firstOrNull;
    if (upi != null && (upi.upiId ?? '').isNotEmpty && !validUpi(upi.upiId!)) {
      return 'UPI id should look like name@bank.';
    }
    return null;
  }

  Future<bool> save() async {
    final err = error;
    if (err != null) {
      UiFeedback.error(err);
      return false;
    }
    saving.value = true;
    try {
      methods.assignAll(await repo.putPaymentMethods(session.salonId, methods.toList()));
      UiFeedback.info('Payment methods saved');
      return true;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      saving.value = false;
    }
  }
}

/// Salon profile, logo, opening hours and closures.
class ProfileController extends GetxController with Loadable {
  ProfileController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final salon = Rxn<SalonProfile>();
  final hours = <HoursRow>[].obs;
  final closures = <Closure>[].obs;
  final saving = false.obs;

  @override
  bool get hasData => salon.value != null;

  Future<void> load() => runLoad(() async {
        final id = session.salonId;
        salon.value = await repo.getSalon(id);
        hours.assignAll(await repo.getHours(id));
        closures.assignAll(await repo.getClosures(id));
      });

  Future<bool> saveProfile(Map<String, dynamic> patch) async {
    saving.value = true;
    try {
      salon.value = await repo.updateSalon(session.salonId, patch);
      session.salon.value = salon.value;
      UiFeedback.info('Salon profile saved');
      return true;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      saving.value = false;
    }
  }

  Future<void> setLogo(String mime, List<int> bytes) async {
    saving.value = true;
    try {
      final id = await repo.uploadImage(kind: 'logo', mime: mime, bytes: bytes, salonId: session.salonId);
      salon.value = await repo.updateSalon(session.salonId, {'logoMediaId': id});
      session.salon.value = salon.value;
      UiFeedback.info('Logo updated');
    } catch (e) {
      session.fail(e);
    } finally {
      saving.value = false;
    }
  }

  void setHours(int i, HoursRow r) => hours[i] = r;

  /// opens must be before closes for open days.
  String? get hoursError {
    for (final h in hours) {
      if (!h.isClosed && h.opens.compareTo(h.closes) >= 0) {
        return 'Opening time must be before closing time.';
      }
    }
    return null;
  }

  Future<bool> saveHours() async {
    final err = hoursError;
    if (err != null) {
      UiFeedback.error(err);
      return false;
    }
    saving.value = true;
    try {
      await repo.putHours(session.salonId, hours.toList());
      UiFeedback.info('Opening hours saved');
      return true;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      saving.value = false;
    }
  }

  Future<void> addClosure(String date, String? reason) async {
    try {
      closures.add(await repo.addClosure(session.salonId, date, reason));
    } catch (e) {
      session.fail(e);
    }
  }

  Future<void> removeClosure(Closure c) async {
    try {
      await repo.deleteClosure(session.salonId, c.id);
      closures.removeWhere((x) => x.id == c.id);
    } catch (e) {
      session.fail(e);
    }
  }
}

class ReviewsController extends GetxController with Loadable {
  ReviewsController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final items = <Review>[].obs;
  final nextCursor = RxnString();
  final busy = false.obs;

  @override
  bool get hasData => items.isNotEmpty;

  double get average => items.isEmpty ? 0 : items.fold<int>(0, (a, r) => a + r.rating) / items.length;

  Future<void> load() => runLoad(() async {
        final p = await repo.reviews(session.salonId);
        items.assignAll(p.items);
        nextCursor.value = p.nextCursor;
      });

  Future<void> loadMore() async {
    if (nextCursor.value == null) return;
    try {
      final p = await repo.reviews(session.salonId, cursor: nextCursor.value);
      items.addAll(p.items);
      nextCursor.value = p.nextCursor;
    } catch (e) {
      session.fail(e);
    }
  }

  Future<bool> reply(Review r, String text) async {
    final t = text.trim();
    if (t.isEmpty || t.length > 1000) {
      UiFeedback.error('Reply must be 1–1000 characters.');
      return false;
    }
    busy.value = true;
    try {
      final u = await repo.replyReview(session.salonId, r.id, t);
      final i = items.indexWhere((x) => x.id == r.id);
      if (i >= 0) items[i] = u;
      return true;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      busy.value = false;
    }
  }
}

/// Read-only customer list derived from bookings/invoices (spec §6).
class CustomersController extends GetxController with Loadable {
  CustomersController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final items = <Customer>[].obs;
  final nextCursor = RxnString();

  @override
  bool get hasData => items.isNotEmpty;

  Future<void> load() => runLoad(() async {
        final p = await repo.customers(session.salonId);
        items.assignAll(p.items);
        nextCursor.value = p.nextCursor;
      });

  Future<void> loadMore() async {
    if (nextCursor.value == null) return;
    try {
      final p = await repo.customers(session.salonId, cursor: nextCursor.value);
      items.addAll(p.items);
      nextCursor.value = p.nextCursor;
    } catch (e) {
      session.fail(e);
    }
  }
}

/// Basic analytics summary (counts + revenue; chart when a daily series exists).
class AnalyticsController extends GetxController with Loadable {
  AnalyticsController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final summary = Rxn<AnalyticsSummary>();
  final rangeDays = 7.obs;

  @override
  bool get hasData => summary.value != null;

  Future<void> load() => runLoad(() async {
        final to = DateTime.now();
        final from = to.subtract(Duration(days: rangeDays.value - 1));
        summary.value = await repo.analytics(session.salonId, from: from, to: to);
      });

  void setRange(int days) {
    rangeDays.value = days;
    load();
  }
}

class AccountController extends GetxController {
  AccountController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;
  final busy = false.obs;

  static String? validateNewPassword(String current, String next, String confirm) {
    if (current.isEmpty) return 'Enter your current password';
    if (next.length < 8) return 'New password needs at least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(next) || !RegExp(r'\d').hasMatch(next)) {
      return 'New password needs a letter and a digit';
    }
    if (next == current) return 'New password must differ from the current one';
    if (next != confirm) return 'Passwords do not match';
    return null;
  }

  Future<String?> changePassword(String current, String next, String confirm) async {
    final err = validateNewPassword(current, next, confirm);
    if (err != null) return err;
    busy.value = true;
    try {
      await repo.changePassword(current, next);
      session.mustChangePassword.value = false;
      return null;
    } on ApiException catch (e) {
      final f = e.fieldIssues;
      return f.isNotEmpty ? 'Current password is incorrect' : e.friendly;
    } catch (e) {
      return errorText(e);
    } finally {
      busy.value = false;
    }
  }
}
