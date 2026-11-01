import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:trim_salon/controllers/base.dart';
import 'package:trim_salon/controllers/bills_controller.dart';
import 'package:trim_salon/controllers/bookings_controller.dart';
import 'package:trim_salon/controllers/services_controller.dart';
import 'package:trim_salon/controllers/settings_controllers.dart';
import 'package:trim_salon/controllers/staff_controller.dart';
import 'package:trim_salon/controllers/walkin_controller.dart';
import 'package:trim_salon/core/errors.dart';
import 'package:trim_salon/core/format.dart';
import 'package:trim_salon/data/mock_repository.dart';
import 'package:trim_salon/data/models.dart';

import 'helpers/fixtures.dart';

void main() {
  test('home queue groups active bookings by staff and picks next up', () async {
    final h = await signedIn('owner');
    final c = BookingsController(h.repo, h.session, clock: fixedNow);
    await c.load();
    expect(c.status.value, LoadStatus.ready);
    final g = c.queueByStaff;
    expect(g.keys, containsAll(['Aarav Mehta', 'Meera Nair']));
    expect(g.values.expand((e) => e).every((b) => b.isActive), isTrue); // completed hidden
    expect(c.nextUp!.id, 'bk-1'); // 11:00 confirmed is the soonest confirmed after 08:00
    expect(c.checkedInCount, 1);
    expect(c.doneCount, 1);
  });

  test('list keeps old data and flags stale when a refresh fails (offline tolerant)', () async {
    final h = await signedIn('owner');
    final repo = _Flaky();
    final c = BookingsController(repo, h.session, clock: fixedNow);
    await c.load();
    final n = c.bookings.length;
    repo.fail = true;
    await c.load();
    expect(c.stale.value, isTrue);
    expect(c.status.value, LoadStatus.ready);
    expect(c.bookings.length, n);
    repo.fail = false;
    await c.load();
    expect(c.stale.value, isFalse);
  });

  test('first load failure shows error state with retry', () async {
    final h = await signedIn('owner');
    final repo = _Flaky()..fail = true;
    final c = BookingsController(repo, h.session, clock: fixedNow);
    await c.load();
    expect(c.status.value, LoadStatus.error);
    expect(c.loadError.value, contains('No connection'));
  });

  test('reschedule: success bumps version; stale version -> VERSION_MISMATCH conflict flag', () async {
    final h = await signedIn('owner');
    final b = (await h.repo.bookings('salon-1', date: isoDate(fixedNow()))).firstWhere((x) => x.id == 'bk-1');
    final c = BookingDetailController(h.repo, h.session, b);
    c.pickedDate.value = fixedNow();
    await c.loadSlots();
    expect(c.slots, isNotEmpty);
    expect(await c.reschedule(c.slots.last), isTrue);
    expect(c.booking.value.version, b.version + 1);

    // Someone else already changed it: our copy is now stale.
    final stale = BookingDetailController(h.repo, h.session, b);
    stale.pickedDate.value = fixedNow();
    await stale.loadSlots();
    expect(await stale.reschedule(stale.slots.first), isFalse);
    expect(stale.conflict.value, isTrue);
    await stale.reload();
    expect(stale.conflict.value, isFalse);
    expect(stale.booking.value.version, b.version + 1);
  });

  test('cancel / no-show / complete update local status', () async {
    final h = await signedIn('owner');
    final list = await h.repo.bookings('salon-1', date: isoDate(fixedNow()));
    final c1 = BookingDetailController(h.repo, h.session, list.firstWhere((b) => b.id == 'bk-3'));
    expect(await c1.noShow(), isTrue);
    expect(c1.booking.value.status, 'no_show');
    final c2 = BookingDetailController(h.repo, h.session, list.firstWhere((b) => b.id == 'bk-9'));
    expect(await c2.cancel(reason: 'asked'), isTrue);
    expect(c2.booking.value.status, 'cancelled');
    final c3 = BookingDetailController(h.repo, h.session, list.firstWhere((b) => b.id == 'bk-2'));
    expect(await c3.complete(), isTrue);
    expect(c3.booking.value.status, 'completed');
  });

  test('walk-in: eligible staff, slots, validation, create, double-book -> SLOT_TAKEN handled', () async {
    final h = await signedIn('owner');
    final c = WalkInController(h.repo, h.session);
    await c.load();
    expect(c.validationError, isNotNull);
    c.name.value = 'Sam';
    c.toggleService('sv-4'); // facial: only Meera does it
    expect(c.eligibleStaff.map((s) => s.id), ['st-2']);
    c.setDate(fixedNow());
    await c.loadSlots();
    expect(c.slots, isNotEmpty);
    expect(c.validationError, 'Pick a time slot');
    c.picked.value = c.slots.first;
    expect(c.validationError, isNull);
    expect(await c.submit(), isTrue);
    expect(c.created.value!.source, 'walk_in');

    // Same slot again for another customer -> taken
    final c2 = WalkInController(h.repo, h.session);
    await c2.load();
    c2.name.value = 'Late';
    c2.toggleService('sv-4');
    c2.setDate(fixedNow());
    c2.slots.assignAll([Slot(staffId: 'st-2', startsAt: c.picked.value!.startsAt, endsAt: c.picked.value!.endsAt)]);
    c2.picked.value = c2.slots.first;
    expect(await c2.submit(), isFalse);
    expect(c2.created.value, isNull);
  });

  test('walk-in phone validation and +91 normalisation', () async {
    final h = await signedIn('owner');
    final c = WalkInController(h.repo, h.session);
    c.name.value = 'X';
    c.phone.value = '98765';
    c.selectedServiceIds.add('sv-1');
    c.picked.value = Slot(staffId: 'st-1', startsAt: DateTime.now(), endsAt: DateTime.now());
    expect(c.validationError, contains('Phone'));
    c.phone.value = '9876543210';
    expect(c.validationError, isNull);
    expect(c.e164Phone, '+919876543210');
  });

  test('service validation: duration 5-480, price cap, buffer', () {
    expect(ServiceValidation.validate(name: 'Cut', durationText: '30', bufferText: '0', priceText: '350'), isEmpty);
    expect(ServiceValidation.validate(name: '', durationText: '30', bufferText: '0', priceText: '350')['name'], isNotNull);
    expect(ServiceValidation.validate(name: 'a', durationText: '4', bufferText: '0', priceText: '1')['duration'], isNotNull);
    expect(ServiceValidation.validate(name: 'a', durationText: '481', bufferText: '0', priceText: '1')['duration'], isNotNull);
    expect(ServiceValidation.validate(name: 'a', durationText: '30', bufferText: '-5', priceText: '1')['buffer'], isNotNull);
    expect(ServiceValidation.validate(name: 'a', durationText: '30', bufferText: '0', priceText: '100001')['price'], isNotNull);
    expect(ServiceValidation.validate(name: 'a', durationText: '30', bufferText: '0', priceText: '100000'), isEmpty);
  });

  test('services: create from template and edit price', () async {
    final h = await signedIn('owner');
    final c = ServicesController(h.repo, h.session);
    await c.load();
    await c.loadTemplates();
    final t = c.templates.first;
    expect(await c.save(template: t, category: t.category, name: t.name, durationMin: 30, bufferMin: 5, pricePaise: 40000), isTrue);
    final created = c.services.last;
    expect(created.templateId, t.id);
    expect(await c.save(existing: created, category: 'Hair', name: created.name, durationMin: 30, bufferMin: 5, pricePaise: 45000), isTrue);
    expect(c.services.last.pricePaise, 45000);
  });

  test('staff: PLAN_LIMIT on the starter plan shows the upgrade message', () async {
    final h = await signedIn('starter');
    final c = StaffController(h.repo, h.session);
    await c.load();
    final err = await c.add(fullName: 'New Person', phone: '+919811111111', tempPassword: 'Welcome123', roleId: 'r-sty');
    expect(err, contains('Upgrade'));
    expect(c.planLimitHit.value, isTrue);
  });

  test('staff: add on pro, validation, role change, deactivate, last owner protected', () async {
    final h = await signedIn('owner');
    final c = StaffController(h.repo, h.session);
    await c.load();
    expect(await c.add(fullName: 'A', tempPassword: 'Welcome123', roleId: 'r-sty'), contains('phone'));
    expect(await c.add(fullName: 'A', phone: '+919811111111', tempPassword: 'weak', roleId: 'r-sty'), contains('Temporary password'));
    expect(await c.add(fullName: 'Neha K', phone: '+919811111111', tempPassword: 'Welcome123', roleId: 'r-sty'), isNull);
    final neha = c.staff.last;
    await c.changeRole(neha, c.roles.firstWhere((r) => r.name == 'receptionist'));
    expect(c.staff.last.roleName, 'receptionist');
    await c.setActive(neha, false);
    expect(c.staff.firstWhere((s) => s.id == neha.id).isActive, isFalse);
    await c.setActive(neha, true);
    expect(c.staff.firstWhere((s) => s.id == neha.id).isActive, isTrue);
    final owner = c.staff.firstWhere((s) => s.roleName == 'owner');
    await c.setActive(owner, false); // blocked by server rule
    expect(c.staff.firstWhere((s) => s.id == owner.id).isActive, isTrue);
    expect(await c.saveServices(neha, ['sv-1']), isTrue);
    expect(c.staff.firstWhere((s) => s.id == neha.id).serviceIds, ['sv-1']);
  });

  test('roles editor only when entitlement allows and permission held', () async {
    final pro = await signedIn('owner');
    final r = RolesController(pro.repo, pro.session);
    expect(r.canEdit, isTrue);
    expect(await r.save(name: 'Senior stylist', permissions: ['booking.view']), isTrue);

    final starter = await signedIn('starter');
    final r2 = RolesController(starter.repo, starter.session);
    expect(r2.canEdit, isFalse);
  });

  test('bills history pages and voids', () async {
    final h = await signedIn('owner');
    for (var i = 0; i < 25; i++) {
      await h.repo.createInvoice('salon-1',
          customerName: 'C$i',
          items: [InvoiceItem(name: 'Cut', qty: 1, unitPricePaise: 1000)],
          discountPaise: 0,
          payments: [InvoicePayment(methodCode: 'cash', amountPaise: 1000)],
          idempotencyKey: 'k$i');
    }
    final c = BillsController(h.repo, h.session);
    await c.load();
    expect(c.items.length, 20);
    expect(c.nextCursor.value, isNotNull);
    await c.loadMore();
    expect(c.items.length, 25);
    expect(c.nextCursor.value, isNull);
    expect(await c.voidInvoice(c.items.first, 'x'), isFalse); // reason too short
    expect(await c.voidInvoice(c.items.first, 'wrong amount'), isTrue);
    expect(c.items.first.isVoid, isTrue);
  });

  test('payment methods: need at least one enabled, UPI id validated, saved', () async {
    final h = await signedIn('owner');
    final c = PaymentMethodsController(h.repo, h.session);
    await c.load();
    c.setUpi('bad id');
    expect(c.error, contains('UPI'));
    c.setUpi('glow@okbank');
    expect(c.error, isNull);
    for (var i = 0; i < c.methods.length; i++) {
      c.toggle(i, false);
    }
    expect(c.error, contains('at least one'));
    c.toggle(0, true);
    expect(await c.save(), isTrue);
    expect((await h.repo.paymentMethods('salon-1')).where((m) => m.isEnabled).length, 1);
  });

  test('read-only plan: writes surface SUBSCRIPTION_INACTIVE and refresh context', () async {
    final h = await signedIn('expired');
    final c = ServicesController(h.repo, h.session);
    await c.load();
    expect(await c.save(category: 'x', name: 'y', durationMin: 30, bufferMin: 0, pricePaise: 100), isFalse);
    expect(h.session.readOnly, isTrue);
  });

  test('change-password validation', () {
    expect(AccountController.validateNewPassword('old12345', 'short', 'short'), isNotNull);
    expect(AccountController.validateNewPassword('old12345', 'newpassword', 'newpassword'), isNotNull); // no digit
    expect(AccountController.validateNewPassword('old12345', 'new12345', 'other123'), isNotNull);
    expect(AccountController.validateNewPassword('old12345', 'old12345', 'old12345'), isNotNull);
    expect(AccountController.validateNewPassword('old12345', 'new12345', 'new12345'), isNull);
  });

  test('subscription: trial countdown, past due and read-only helpers', () {
    final now = DateTime.utc(2026, 11, 1);
    final t = Subscription(planCode: 'pro', status: 'trialing', trialEndsAt: now.add(const Duration(days: 9, hours: 2)));
    expect(t.trialDaysLeft(now), 10);
    expect(Subscription(planCode: 'pro', status: 'past_due').isPastDue, isTrue);
    expect(Subscription(planCode: 'pro', status: 'past_due').isReadOnly, isFalse);
    for (final s in ['halted', 'expired', 'cancelled']) {
      expect(Subscription(planCode: 'pro', status: s).isReadOnly, isTrue);
    }
  });
}

/// Mock that can simulate a dropped connection for `bookings`.
class _Flaky extends MockRepository {
  _Flaky() : super(now: fixedNow());
  bool fail = false;

  @override
  Future<List<Booking>> bookings(String salonId, {required String date, String? staffId, String? status}) {
    if (fail) throw ApiException(status: 0, code: 'NETWORK', message: 'offline');
    return super.bookings(salonId, date: date, staffId: staffId, status: status);
  }
}
