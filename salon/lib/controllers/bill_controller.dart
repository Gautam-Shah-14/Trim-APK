import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../core/errors.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'bill_calc.dart';
import 'session_controller.dart';

/// Quick bill: pick services/items, discount, split payments, submit with an
/// idempotency key. Payment methods are limited to the salon's ENABLED ones.
class BillController extends GetxController {
  BillController(this.repo, this.session, {this.booking});
  final TrimRepository repo;
  final SessionController session;
  final Booking? booking;

  final services = <SalonService>[].obs;
  final methods = <PaymentMethod>[].obs;
  final lines = <BillLine>[].obs;
  final payments = <PaymentLine>[].obs;
  final discountPaise = 0.obs;
  final customerName = ''.obs;
  final customerPhone = ''.obs;

  final loading = true.obs;
  final loadError = RxnString();
  final submitting = false.obs;
  final problems = <String>[].obs;
  final invoice = Rxn<Invoice>();

  String? _lastFingerprint;
  String? _key;

  Set<String> get enabledCodes => methods.where((m) => m.isEnabled).map((m) => m.code).toSet();
  List<PaymentMethod> get enabledMethods => methods.where((m) => m.isEnabled).toList();

  int get subtotal => BillCalc.subtotal(lines);
  int get total => BillCalc.total(lines, discountPaise.value);
  int get paid => BillCalc.paid(payments);
  int get remaining => total - paid;

  Future<void> load() async {
    loading.value = true;
    loadError.value = null;
    try {
      final r = await Future.wait([repo.services(session.salonId), repo.paymentMethods(session.salonId)]);
      services.assignAll((r[0] as List<SalonService>).where((s) => s.isActive));
      methods.assignAll(r[1] as List<PaymentMethod>);
      final b = booking;
      if (b != null && lines.isEmpty) {
        customerName.value = b.customerName;
        customerPhone.value = b.customerPhone ?? '';
        for (final it in b.items) {
          lines.add(BillLine(serviceId: it.serviceId, name: it.name, unitPricePaise: it.pricePaise));
        }
      }
    } catch (e) {
      loadError.value = errorText(e);
    } finally {
      loading.value = false;
    }
  }

  void addService(SalonService s) {
    final i = lines.indexWhere((l) => l.serviceId == s.id);
    if (i >= 0) {
      lines[i].qty++;
      lines.refresh();
    } else {
      lines.add(BillLine(serviceId: s.id, name: s.name, unitPricePaise: s.pricePaise));
    }
    problems.clear();
  }

  void addCustom(String name, int pricePaise) {
    lines.add(BillLine(name: name.trim(), unitPricePaise: pricePaise));
    problems.clear();
  }

  void setQty(int i, int qty) {
    if (qty < 1) {
      lines.removeAt(i);
    } else {
      lines[i].qty = qty;
      lines.refresh();
    }
  }

  void setPrice(int i, int paise) {
    lines[i].unitPricePaise = paise;
    lines.refresh();
  }

  void removeLine(int i) => lines.removeAt(i);

  void setDiscount(int paise) => discountPaise.value = paise < 0 ? 0 : paise;

  /// Add a payment line prefilled with whatever is still due.
  void addPayment(String code) {
    final due = remaining > 0 ? remaining : 0;
    payments.add(PaymentLine(methodCode: code, amountPaise: due));
  }

  void setPaymentAmount(int i, int paise) {
    payments[i].amountPaise = paise;
    payments.refresh();
  }

  void setPaymentMethod(int i, String code) {
    payments[i].methodCode = code;
    payments.refresh();
  }

  void setPaymentRef(int i, String ref) => payments[i].reference = ref;
  void removePayment(int i) => payments.removeAt(i);

  /// One full-amount payment (common case).
  void payAllWith(String code) {
    payments.assignAll([PaymentLine(methodCode: code, amountPaise: total)]);
  }

  List<String> validate() => BillCalc.validate(
      lines: lines.toList(),
      discountPaise: discountPaise.value,
      payments: payments.toList(),
      enabledMethodCodes: enabledCodes);

  String _fingerprint() => [
        customerName.value.trim(),
        customerPhone.value.trim(),
        booking?.id,
        discountPaise.value,
        lines.map((l) => '${l.serviceId}|${l.name}|${l.qty}|${l.unitPricePaise}').join(';'),
        payments.map((p) => '${p.methodCode}|${p.amountPaise}|${p.reference}').join(';'),
      ].join('#');

  /// Same body -> same key (a retry after a network drop is deduplicated by the
  /// server); changed body -> fresh key (otherwise 422 "same key, different body").
  String _idempotencyKey() {
    final fp = _fingerprint();
    if (fp != _lastFingerprint || _key == null) {
      _lastFingerprint = fp;
      _key = const Uuid().v4();
    }
    return _key!;
  }

  Future<bool> submit() async {
    if (submitting.value) return false;
    if (customerName.value.trim().isEmpty) {
      problems.assignAll(['Enter the customer name.']);
      return false;
    }
    final errs = validate();
    problems.assignAll(errs);
    if (errs.isNotEmpty) return false;
    submitting.value = true;
    try {
      invoice.value = await repo.createInvoice(session.salonId,
          bookingId: booking?.id,
          customerName: customerName.value.trim(),
          customerPhone: customerPhone.value.trim().isEmpty ? null : customerPhone.value.trim(),
          items: lines.map((l) => l.toItem()).toList(),
          discountPaise: discountPaise.value,
          payments: payments
              .map((p) => InvoicePayment(methodCode: p.methodCode, amountPaise: p.amountPaise, reference: p.reference))
              .toList(),
          idempotencyKey: _idempotencyKey());
      return true;
    } on ApiException catch (e) {
      if (e.code == 'VALIDATION_FAILED' && e.fieldIssues.isNotEmpty) {
        problems.assignAll(e.fieldIssues.entries.map((x) => '${x.key}: ${x.value}'));
      }
      session.fail(e);
      return false;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      submitting.value = false;
    }
  }
}
