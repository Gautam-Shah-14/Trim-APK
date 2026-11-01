import 'package:flutter_test/flutter_test.dart';
import 'package:trim_salon/controllers/session_controller.dart';
import 'package:trim_salon/core/permissions.dart';

import 'helpers/fixtures.dart';

void main() {
  test('stylist sees only booking.view/checkin/services.view', () {
    const a = Access({Perm.bookingView, Perm.checkinScan, Perm.servicesView});
    expect(a.canViewBookings, isTrue);
    expect(a.canScan, isTrue);
    expect(a.canViewServices, isTrue);
    expect(a.canWalkIn, isFalse);
    expect(a.canBill, isFalse);
    expect(a.canViewBills, isFalse);
    expect(a.canManageStaff, isFalse);
    expect(a.canEditServices, isFalse);
  });

  test('read-only subscription disables writes but not viewing/scan/status changes', () {
    final a = Access(Perm.all.toSet(), readOnly: true);
    expect(a.canWalkIn, isFalse);
    expect(a.canBill, isFalse);
    expect(a.canEditServices, isFalse);
    expect(a.canManageStaff, isFalse);
    expect(a.canEditSettings, isFalse);
    expect(a.canConfigurePayments, isFalse);
    expect(a.canViewBookings, isTrue);
    expect(a.canViewBills, isTrue);
    expect(a.canScan, isTrue);
    expect(a.canUpdateBooking, isTrue);
  });

  test('owner has everything when plan is active', () {
    final a = Access(Perm.all.toSet());
    for (final p in Perm.all) {
      expect(a.has(p), isTrue);
    }
    expect(a.canBill && a.canWalkIn && a.canVoid && a.canManageRoles, isTrue);
  });

  test('none grants nothing', () {
    for (final p in Perm.all) {
      expect(Access.none.has(p), isFalse);
    }
  });

  test('session exposes the permission list from login (receptionist)', () async {
    final h = await signedIn('reception');
    expect(h.routes.last, Routes.shell);
    expect(h.session.access.canWalkIn, isTrue);
    expect(h.session.access.canBill, isTrue);
    expect(h.session.access.canVoid, isFalse);
    expect(h.session.access.canManageStaff, isFalse);
  });

  test('stylist session cannot bill or manage', () async {
    final h = await signedIn('stylist');
    expect(h.session.access.canScan, isTrue);
    expect(h.session.access.canViewBills, isFalse);
    expect(h.session.access.canEditSettings, isFalse);
  });

  test('expired subscription flips session access to read-only', () async {
    final h = await signedIn('expired');
    expect(h.session.readOnly, isTrue);
    expect(h.session.access.canWalkIn, isFalse);
    expect(h.session.access.canScan, isTrue);
  });

  test('multiple memberships route to the salon switcher, then to the shell', () async {
    final h = await signedIn('multi');
    expect(h.routes.last, Routes.switcher);
    expect(h.session.active.value, isNull);
    await h.session.selectSalon(h.session.memberships.last);
    expect(h.routes.last, Routes.shell);
    expect(h.session.salonId, 'salon-2');
    // The second membership is a manager: no roles.manage.
    expect(h.session.access.canManageRoles, isFalse);
  });

  test('bad credentials surface a message and do not navigate', () async {
    final h = await signedIn('owner');
    final ok = await h.session.login('owner', 'short');
    expect(ok, isFalse);
    expect(h.session.loginError.value, isNotNull);
  });
}
