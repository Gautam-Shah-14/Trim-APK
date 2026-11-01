import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:trim_salon/app.dart';
import 'package:trim_salon/controllers/base.dart';
import 'package:trim_salon/controllers/scan_controller.dart';
import 'package:trim_salon/core/token_store.dart';
import 'package:trim_salon/data/mock_repository.dart';
import 'package:trim_salon/data/models.dart';
import 'package:trim_salon/services/bill_pdf.dart';
import 'package:trim_salon/theme/tokens.dart';
import 'package:trim_salon/ui/scan_page.dart';

void main() {
  testWidgets('every scan outcome renders a distinct, readable result screen', (t) async {
    final titles = <String>{};
    for (final o in ScanOutcome.values) {
      await t.pumpWidget(MaterialApp(
        theme: TrimTheme.light(),
        home: Builder(
            builder: (c) => ScanResultView(
                result: ScanResult(o, booking: o == ScanOutcome.success ? _booking() : null, message: 'msg'),
                onNext: () {})),
      ));
      final style = t.widget<Text>(find.byType(Text).at(0));
      titles.add(style.data!);
      expect(find.text('Scan next'), findsOneWidget);
    }
    expect(titles.length, greaterThanOrEqualTo(8));
  });

  test('bill PDF builds a non-empty document', () async {
    final inv = Invoice(
      id: 'i',
      invoiceNo: 'GLW-2026-000001',
      customerName: 'Asha',
      subtotalPaise: 50000,
      discountPaise: 0,
      totalPaise: 50000,
      status: 'paid',
      createdAt: DateTime.now().toUtc(),
      items: [InvoiceItem(name: 'Haircut', qty: 1, unitPricePaise: 50000)],
      payments: [InvoicePayment(methodCode: 'cash', amountPaise: 50000)],
    );
    final bytes = await BillPdf.build(invoice: inv, salon: SalonProfile(id: 's', name: 'Glow Studio', billFooter: 'Thanks'));
    expect(bytes.length, greaterThan(500));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  testWidgets('app boots in mock mode, logs in and shows the home queue', (t) async {
    Get.reset();
    UiFeedback.sink = (m, {bool error = false}) {};
    AppDeps.init(repo: MockRepository(), tokens: MemoryTokenStore());
    await t.pumpWidget(const TrimSalonApp());
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Sign in'), findsWidgets);
    await t.enterText(find.byType(TextFormField).at(0), 'owner');
    await t.enterText(find.byType(TextFormField).at(1), 'password1');
    await t.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Glow Studio'), findsWidgets);
    expect(find.text('NEXT UP'), findsOneWidget);
    expect(find.text('Walk-in'), findsOneWidget);
  });
}

Booking _booking() => Booking(
    id: 'b',
    customerName: 'Priya',
    staffId: 's',
    status: 'checked_in',
    startsAt: DateTime.now().toUtc(),
    endsAt: DateTime.now().toUtc(),
    totalDurationMin: 30,
    totalPricePaise: 100);
