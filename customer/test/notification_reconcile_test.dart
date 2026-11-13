import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:trim/data/mock_repositories.dart';
import 'package:trim/data/models.dart';
import 'package:trim/notifications/local_notification_scheduler.dart';
import 'package:trim/notifications/notification_planner.dart';
import 'package:trim/notifications/notification_reconciler.dart';
import 'package:trim/notifications/notification_service.dart';
import 'package:trim/notifications/notification_settings.dart';
import 'package:trim/services/services.dart';

import 'notification_planner_test.dart' show bk, ist;

class FakeScheduler implements NotificationScheduler {
  final Map<int, PlannedNotification> pending = {};
  int scheduleCalls = 0, cancelCalls = 0;
  @override
  Future<Set<int>> pendingIds() async => pending.keys.toSet();
  @override
  Future<void> schedule(PlannedNotification n) async {
    scheduleCalls++;
    pending[n.id] = n;
  }

  @override
  Future<void> cancel(int id) async {
    cancelCalls++;
    pending.remove(id);
  }

  @override
  Future<void> cancelAll() async => pending.clear();
}

class FakePermission implements NotificationPermission {
  bool granted;
  int requests = 0;
  FakePermission({this.granted = false});
  @override
  Future<bool> isGranted() async => granted;
  @override
  Future<bool> request() async {
    requests++;
    granted = true;
    return true;
  }
}

void main() {
  final now = ist(2026, 11, 20, 18);
  late FakeScheduler sch;
  late MemoryStore store;
  late NotificationService svc;

  setUp(() {
    sch = FakeScheduler();
    store = MemoryStore();
    svc = NotificationService(
      bookings: MockBookingRepository(MockBackend(latency: Duration.zero)),
      store: store,
      scheduler: sch,
      clock: () => now,
    );
  });

  final upcoming = bk(start: ist(2026, 11, 21, 16, 30));
  final visit = bk(id: 'v1', status: BookingStatus.completed, start: ist(2026, 11, 1, 11, 10), reviewed: true);

  group('reconcile', () {
    test('schedules the plan; running twice changes nothing', () async {
      final r1 = await svc.reconcileWith([upcoming]);
      expect(r1.scheduled, hasLength(2));
      expect(sch.pending.values.map((e) => e.kind).toSet(),
          {NotificationKind.morningReminder, NotificationKind.twoHourReminder});
      final calls = sch.scheduleCalls;
      final r2 = await svc.reconcileWith([upcoming]);
      expect(r2.changedNothing, isTrue);
      expect(sch.scheduleCalls, calls);
      expect(sch.cancelCalls, 0);
    });

    test('cancels stale ids (cancelled booking, unknown leftovers)', () async {
      await svc.reconcileWith([upcoming]);
      sch.pending[424242] = sch.pending.values.first; // leftover from an older plan
      final cancelled = Booking(
          id: upcoming.id, salonId: 's1', salonName: 'Golden Scissors', staffId: 'st1',
          status: BookingStatus.cancelled, startsAt: upcoming.startsAt, endsAt: upcoming.endsAt,
          totalDurationMin: 50, totalPricePaise: 0);
      final r = await svc.reconcileWith([cancelled]);
      expect(sch.pending, isEmpty);
      expect(r.cancelled, hasLength(3));
    });

    test('reschedule replaces in place: same ids, new times', () async {
      await svc.reconcileWith([upcoming]);
      final ids = sch.pending.keys.toSet();
      final moved = bk(start: ist(2026, 11, 23, 12));
      final r = await svc.reconcileWith([moved]);
      expect(sch.pending.keys.toSet(), ids);
      expect(r.cancelled, isEmpty);
      expect(r.scheduled, hasLength(2));
      expect(sch.pending.values.map((e) => e.at), contains(ist(2026, 11, 23, 10)));
    });

    test('a notification that already fired (no longer pending) is not re-added once past', () async {
      await svc.reconcileWith([upcoming]);
      sch.pending.clear(); // delivered
      final later = NotificationService(
          bookings: MockBookingRepository(MockBackend(latency: Duration.zero)),
          store: store, scheduler: sch, clock: () => ist(2026, 11, 21, 15));
      await later.reconcileWith([upcoming]);
      expect(sch.pending, isEmpty);
    });

    test('logout clears everything', () async {
      await svc.reconcileWith([upcoming, visit]);
      expect(sch.pending, isNotEmpty);
      await svc.clearAll();
      expect(sch.pending, isEmpty);
      // and a fresh reconcile after login schedules again
      expect((await svc.reconcileWith([upcoming])).scheduled, hasLength(2));
    });
  });

  group('prefs and history', () {
    test('turning offers off removes the nudges, reminders stay', () async {
      final n = NotificationService(
          bookings: MockBookingRepository(MockBackend(latency: Duration.zero)),
          store: store, scheduler: sch, clock: () => ist(2026, 11, 2, 10));
      await n.reconcileWith([visit]);
      expect(sch.pending.values.where((e) => e.channel == NotificationChannelKind.offers), hasLength(2));
      await n.setPrefs(const NotificationPrefs(offers: false));
      expect(sch.pending, isEmpty);
      expect((await n.prefs()).offers, isFalse);
      expect((await n.prefs()).bookingReminders, isTrue);
    });

    test('a promo whose time passed is recorded in history and not sent again', () async {
      var t = ist(2026, 11, 2, 10);
      final n = NotificationService(
          bookings: MockBookingRepository(MockBackend(latency: Duration.zero)),
          store: store, scheduler: sch, clock: () => t);
      await n.reconcileWith([visit]);
      t = ist(2026, 11, 30, 10); // first nudge (29 Nov 12:00) delivered
      sch.pending.removeWhere((_, v) => v.kind == NotificationKind.promoNudge);
      await n.reconcileWith([visit]);
      final kinds = sch.pending.values.map((e) => e.kind).toList();
      expect(kinds, [NotificationKind.promoFollowUp]);
      expect(await store.read('notif.promoHistory'), contains('2026-11-29T06:30:00.000Z'));
    });
  });

  group('widgets', () {
    Widget app(Widget home) => MaterialApp(home: home);

    testWidgets('settings: toggles persist, permission hint and allow button', (tester) async {
      final perm = FakePermission(granted: false);
      var tests = 0;
      final c = NotificationSettingsController(svc, perm, sendTest: () async => tests++);
      Get.put(c);
      await tester.pumpWidget(app(NotificationSettingsPage(c: c, showDebugTest: true)));
      await tester.pumpAndSettle();

      expect(find.text('Booking reminders'), findsOneWidget);
      expect(find.text('Offers and suggestions'), findsOneWidget);
      expect(find.byKey(const Key('permission-hint')), findsOneWidget);

      await tester.tap(find.byKey(const Key('toggle-offers')));
      await tester.pumpAndSettle();
      expect((await svc.prefs()).offers, isFalse);
      expect((await svc.prefs()).bookingReminders, isTrue);

      await tester.tap(find.text('Allow notifications'));
      await tester.pumpAndSettle();
      expect(perm.requests, 1);
      expect(find.byKey(const Key('permission-hint')), findsNothing);

      await tester.tap(find.byKey(const Key('send-test')));
      expect(tests, 1);
      Get.delete<NotificationSettingsController>();
    });

    testWidgets('settings: test button hidden outside debug', (tester) async {
      final c = NotificationSettingsController(svc, FakePermission(granted: true), sendTest: () async {});
      Get.put(c);
      await tester.pumpWidget(app(NotificationSettingsPage(c: c, showDebugTest: false)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('send-test')), findsNothing);
      expect(find.byKey(const Key('permission-hint')), findsNothing);
      Get.delete<NotificationSettingsController>();
    });

    testWidgets('rationale sheet before the system dialog, asked only once', (tester) async {
      final perm = FakePermission(granted: false);
      await tester.pumpWidget(app(Builder(
          builder: (ctx) => Scaffold(
                body: TextButton(
                    onPressed: () => maybeAskForNotifications(ctx, store, perm),
                    child: const Text('confirmed')),
              ))));
      await tester.tap(find.text('confirmed'));
      await tester.pumpAndSettle();
      expect(find.text('Get a reminder before your visit?'), findsOneWidget);
      expect(perm.requests, 0); // nothing asked before the user chooses
      await tester.tap(find.byKey(const Key('rationale-allow')));
      await tester.pumpAndSettle();
      expect(perm.requests, 1);

      perm.granted = false; // even if denied, never nag again
      await tester.tap(find.text('confirmed'));
      await tester.pumpAndSettle();
      expect(find.text('Get a reminder before your visit?'), findsNothing);
    });

    testWidgets('rationale "Not now" does not trigger the system dialog', (tester) async {
      final perm = FakePermission(granted: false);
      await tester.pumpWidget(app(Builder(
          builder: (ctx) => Scaffold(
                body: TextButton(
                    onPressed: () => maybeAskForNotifications(ctx, MemoryStore(), perm),
                    child: const Text('confirmed')),
              ))));
      await tester.tap(find.text('confirmed'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rationale-later')));
      await tester.pumpAndSettle();
      expect(perm.requests, 0);
    });
  });
}
