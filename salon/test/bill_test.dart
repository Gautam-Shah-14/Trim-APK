import 'package:flutter_test/flutter_test.dart';
import 'package:trim_salon/controllers/bill_calc.dart';
import 'package:trim_salon/controllers/bill_controller.dart';
import 'package:trim_salon/core/errors.dart';
import 'package:trim_salon/core/format.dart';
import 'package:trim_salon/data/mock_repository.dart';
import 'package:trim_salon/data/models.dart';

import 'helpers/fixtures.dart';

BillLine l(String n, int price, [int qty = 1]) => BillLine(name: n, unitPricePaise: price, qty: qty);
PaymentLine p(String m, int a) => PaymentLine(methodCode: m, amountPaise: a);
const enabled = {'cash', 'upi', 'card'};

/// Records idempotency keys and can simulate one network drop.
class KeySpy extends MockRepository {
  KeySpy() : super(now: fixedNow());
  final keys = <String>[];
  bool failNext = false;

  @override
  Future<Invoice> createInvoice(String salonId,
      {String? bookingId,
      required String customerName,
      String? customerPhone,
      required List<InvoiceItem> items,
      required int discountPaise,
      required List<InvoicePayment> payments,
      required String idempotencyKey}) {
    keys.add(idempotencyKey);
    if (failNext) {
      failNext = false;
      throw ApiException(status: 0, code: 'NETWORK', message: 'drop');
    }
    return super.createInvoice(salonId,
        bookingId: bookingId,
        customerName: customerName,
        customerPhone: customerPhone,
        items: items,
        discountPaise: discountPaise,
        payments: payments,
        idempotencyKey: idempotencyKey);
  }
}

void main() {
  group('BillCalc', () {
    test('totals', () {
      final lines = [l('Cut', 35000), l('Spa', 90000, 2)];
      expect(BillCalc.subtotal(lines), 215000);
      expect(BillCalc.total(lines, 15000), 200000);
    });

    test('valid split payment equals total', () {
      expect(BillCalc.validate(lines: [l('Cut', 50000)], discountPaise: 0, payments: [p('cash', 20000), p('upi', 30000)], enabledMethodCodes: enabled), isEmpty);
    });

    test('short and over payments are rejected', () {
      expect(BillCalc.validate(lines: [l('Cut', 50000)], discountPaise: 0, payments: [p('cash', 40000)], enabledMethodCodes: enabled), isNotEmpty);
      expect(BillCalc.validate(lines: [l('Cut', 50000)], discountPaise: 0, payments: [p('cash', 60000)], enabledMethodCodes: enabled), isNotEmpty);
    });

    test('disabled method, zero amount, empty bill, bad discount', () {
      expect(BillCalc.validate(lines: [l('Cut', 100)], discountPaise: 0, payments: [p('wallet', 100)], enabledMethodCodes: enabled), isNotEmpty);
      expect(BillCalc.validate(lines: [l('Cut', 100)], discountPaise: 0, payments: [p('cash', 0), p('cash', 100)], enabledMethodCodes: enabled), isNotEmpty);
      expect(BillCalc.validate(lines: [], discountPaise: 0, payments: [], enabledMethodCodes: enabled), isNotEmpty);
      expect(BillCalc.validate(lines: [l('Cut', 100)], discountPaise: 200, payments: [], enabledMethodCodes: enabled), isNotEmpty);
      expect(BillCalc.validate(lines: [l('Cut', 100)], discountPaise: -1, payments: [p('cash', 100)], enabledMethodCodes: enabled), isNotEmpty);
    });

    test('price above cap rejected', () {
      expect(BillCalc.validate(lines: [l('Gold', 10000001)], discountPaise: 0, payments: [p('cash', 10000001)], enabledMethodCodes: enabled), isNotEmpty);
    });

    test('100% discount needs no payment', () {
      expect(BillCalc.validate(lines: [l('Cut', 100)], discountPaise: 100, payments: [], enabledMethodCodes: enabled), isEmpty);
    });
  });

  group('money formatting', () {
    test('paise <-> rupees', () {
      expect(formatPaise(129900), '₹1,299');
      expect(formatPaise(50), '₹0.50');
      expect(formatPaise(10000000), '₹1,00,000');
      expect(parseRupeesToPaise('499.5'), 49950);
      expect(parseRupeesToPaise('abc'), isNull);
      expect(parseRupeesToPaise('1,299'), 129900);
    });
  });

  group('BillController (mock repo)', () {
    test('split payment bill saves with enabled methods only', () async {
      final h = await signedIn('owner');
      final c = BillController(h.repo, h.session);
      await c.load();
      expect(c.enabledCodes, {'cash', 'card', 'upi'});
      c.customerName.value = 'Asha';
      c.addService(c.services.first);
      c.addService(c.services.first); // qty 2 -> 70000
      c.setDiscount(10000);
      expect(c.total, 60000);
      c.payAllWith('cash');
      c.setPaymentAmount(0, 25000);
      c.addPayment('upi'); // prefilled with the remaining 35000
      expect(c.payments[1].amountPaise, 35000);
      expect(await c.submit(), isTrue);
      expect(c.invoice.value!.totalPaise, 60000);
      expect(c.invoice.value!.payments.length, 2);
      expect((await h.repo.invoices('salon-1')).items.length, 1);
    });

    test('disabled method cannot be submitted', () async {
      final h = await signedIn('owner');
      final c = BillController(h.repo, h.session);
      await c.load();
      c.customerName.value = 'Asha';
      c.addService(c.services.first);
      c.payAllWith('wallet');
      expect(await c.submit(), isFalse);
      expect(c.problems, isNotEmpty);
    });

    test('retry of the same body reuses the idempotency key; an edited body gets a new one', () async {
      final h = await signedIn('owner');
      final spy = KeySpy();
      final c = BillController(spy, h.session);
      await c.load();
      c.customerName.value = 'Asha';
      c.addService(c.services.first);
      c.payAllWith('cash');
      spy.failNext = true;
      expect(await c.submit(), isFalse); // network drop
      expect(await c.submit(), isTrue); // retry succeeds
      expect(spy.keys[0], spy.keys[1]);

      final c2 = BillController(spy, h.session);
      await c2.load();
      c2.customerName.value = 'Bina';
      c2.addService(c2.services.first);
      c2.payAllWith('cash');
      spy.failNext = true;
      await c2.submit(); // key 3
      c2.addService(c2.services.first); // body changed
      c2.payAllWith('cash');
      await c2.submit(); // key 4
      expect(spy.keys[2] == spy.keys[3], isFalse);
    });

    test('read-only plan: server rejects and the bill is not saved', () async {
      final h = await signedIn('expired');
      final c = BillController(h.repo, h.session);
      await c.load();
      c.customerName.value = 'A';
      c.addService(c.services.first);
      c.payAllWith('cash');
      expect(await c.submit(), isFalse);
      expect(c.invoice.value, isNull);
    });
  });
}
