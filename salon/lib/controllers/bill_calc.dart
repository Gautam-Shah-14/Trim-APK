import '../data/models.dart';

/// Server hard cap per price (₹1,00,000 in paise) — spec §7.9.
const maxPricePaise = 10000000;

class BillLine {
  BillLine({this.serviceId, required this.name, this.qty = 1, required this.unitPricePaise});
  final String? serviceId;
  final String name;
  int qty;
  int unitPricePaise;
  int get totalPaise => qty * unitPricePaise;
  InvoiceItem toItem() =>
      InvoiceItem(serviceId: serviceId, name: name, qty: qty, unitPricePaise: unitPricePaise);
}

class PaymentLine {
  PaymentLine({required this.methodCode, required this.amountPaise, this.reference});
  String methodCode;
  int amountPaise;
  String? reference;
}

/// Pure bill maths + validation (mirrors what the server recomputes/validates).
class BillCalc {
  static int subtotal(Iterable<BillLine> lines) => lines.fold(0, (a, l) => a + l.totalPaise);

  static int total(Iterable<BillLine> lines, int discountPaise) =>
      subtotal(lines) - discountPaise;

  static int paid(Iterable<PaymentLine> pays) => pays.fold(0, (a, p) => a + p.amountPaise);

  /// total - paid: > 0 means still to collect, < 0 means over-collected.
  static int remaining(Iterable<BillLine> lines, int discountPaise, Iterable<PaymentLine> pays) =>
      total(lines, discountPaise) - paid(pays);

  /// Returns human-readable problems; empty list = OK to submit.
  static List<String> validate({
    required List<BillLine> lines,
    required int discountPaise,
    required List<PaymentLine> payments,
    required Set<String> enabledMethodCodes,
  }) {
    final errs = <String>[];
    if (lines.isEmpty) errs.add('Add at least one service or item.');
    for (final l in lines) {
      if (l.name.trim().isEmpty) errs.add('An item has no name.');
      if (l.qty < 1) errs.add('${l.name}: quantity must be at least 1.');
      if (l.unitPricePaise < 0 || l.unitPricePaise > maxPricePaise) {
        errs.add('${l.name}: price must be between ₹0 and ₹1,00,000.');
      }
    }
    final sub = subtotal(lines);
    if (discountPaise < 0) errs.add('Discount cannot be negative.');
    if (discountPaise > sub) errs.add('Discount cannot exceed the subtotal.');
    final tot = sub - discountPaise;
    if (lines.isNotEmpty && discountPaise >= 0 && discountPaise <= sub) {
      if (payments.isEmpty && tot > 0) errs.add('Add a payment.');
      for (final p in payments) {
        if (p.amountPaise <= 0) errs.add('Payment amounts must be more than ₹0.');
        if (!enabledMethodCodes.contains(p.methodCode)) {
          errs.add('${p.methodCode} is not enabled for this salon.');
        }
      }
      final diff = tot - paid(payments);
      if (diff > 0) errs.add('Payments are short by the remaining amount.');
      if (diff < 0) errs.add('Payments exceed the total.');
    }
    return errs;
  }
}
