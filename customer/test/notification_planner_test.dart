import 'package:flutter_test/flutter_test.dart';
import 'package:trim/data/models.dart';
import 'package:trim/notifications/notification_planner.dart';

/// IST wall time -> UTC instant.
DateTime ist(int y, int m, int d, int h, [int min = 0]) =>
    DateTime.utc(y, m, d, h, min).subtract(const Duration(hours: 5, minutes: 30));

Booking bk({
  String id = 'b1',
  BookingStatus status = BookingStatus.confirmed,
  required DateTime start,
  int minutes = 50,
  bool reviewed = false,
  String? timezone,
}) =>
    Booking(
      id: id,
      salonId: 's1',
      salonName: 'Golden Scissors',
      staffId: 'st1',
      staffName: 'Aarav',
      status: status,
      startsAt: start,
      endsAt: start.add(Duration(minutes: minutes)),
      totalDurationMin: minutes,
      totalPricePaise: 45000,
      items: const [BookingItem('Haircut', 30, 30000), BookingItem('Beard trim', 20, 15000)],
      reviewed: reviewed,
      timezone: timezone,
    );

List<PlannedNotification> run(
  List<Booking> bookings, {
  required DateTime now,
  NotificationPrefs prefs = const NotificationPrefs(),
  List<DateTime> history = const [],
  LastVisit? last,
}) =>
    NotificationPlanner.plan(
      bookings: bookings,
      lastCompletedVisit: last ?? NotificationPlanner.lastVisitOf(bookings),
      prefs: prefs,
      history: history,
      now: now,
    );

PlannedNotification? kind(List<PlannedNotification> l, NotificationKind k) {
  for (final n in l) {
    if (n.kind == k) return n;
  }
  return null;
}

void main() {
  final now = ist(2026, 11, 20, 18); // Fri 20 Nov, 18:00 IST

  group('reminders', () {
    test('morning-of at 08:00 local and 2 hours before, with Trim copy', () {
      final l = run([bk(start: ist(2026, 11, 21, 16, 30))], now: now);
      final m = kind(l, NotificationKind.morningReminder)!;
      final t = kind(l, NotificationKind.twoHourReminder)!;
      expect(m.at, ist(2026, 11, 21, 8));
      expect(t.at, ist(2026, 11, 21, 14, 30));
      expect(m.title, 'Today, 4:30 PM at Golden Scissors');
      expect(m.body, 'Haircut, Beard trim with Aarav. Show your QR at the counter.');
      expect(t.title, 'In 2 hours: Golden Scissors');
      expect(t.body, 'Haircut, Beard trim at 4:30 PM. Tap to open your ticket.');
      expect(m.payload, 'ticket:b1');
      expect(m.actionLabel, 'View ticket');
      expect(m.channel, NotificationChannelKind.bookingReminders);
    });

    test('boundary: start 10:29 gets no morning reminder, 10:30 does', () {
      final a = run([bk(start: ist(2026, 11, 21, 10, 29))], now: now);
      final b = run([bk(start: ist(2026, 11, 21, 10, 30))], now: now);
      expect(kind(a, NotificationKind.morningReminder), isNull);
      expect(kind(a, NotificationKind.twoHourReminder)!.at, ist(2026, 11, 21, 8, 29));
      expect(kind(b, NotificationKind.morningReminder)!.at, ist(2026, 11, 21, 8));
    });

    test('08:00 already past on the booking day: morning skipped, 2h kept', () {
      final l = run([bk(start: ist(2026, 11, 21, 15))], now: ist(2026, 11, 21, 9));
      expect(kind(l, NotificationKind.morningReminder), isNull);
      expect(kind(l, NotificationKind.twoHourReminder)!.at, ist(2026, 11, 21, 13));
    });

    test('booking created less than 2 hours before start: no reminders', () {
      final l = run([bk(start: ist(2026, 11, 21, 15))], now: ist(2026, 11, 21, 13, 30));
      expect(l, isEmpty);
    });

    test('exactly at the reminder time counts as past', () {
      final l = run([bk(start: ist(2026, 11, 21, 15))], now: ist(2026, 11, 21, 13));
      expect(l, isEmpty);
    });

    test('past bookings produce nothing', () {
      expect(run([bk(start: ist(2026, 11, 19, 15))], now: now), isEmpty);
    });

    test('cancelled, no-show, expired, held and checked-in produce nothing', () {
      for (final s in [
        BookingStatus.cancelled,
        BookingStatus.noShow,
        BookingStatus.expired,
        BookingStatus.held,
        BookingStatus.checkedIn
      ]) {
        expect(run([bk(status: s, start: ist(2026, 11, 22, 15))], now: now), isEmpty, reason: '$s');
      }
    });

    test('reschedule keeps ids and moves times', () {
      final before = run([bk(start: ist(2026, 11, 21, 16, 30))], now: now);
      final after = run([bk(start: ist(2026, 11, 23, 11))], now: now);
      expect(after.map((e) => e.id).toSet(), before.map((e) => e.id).toSet());
      expect(kind(after, NotificationKind.twoHourReminder)!.at, ist(2026, 11, 23, 9));
      expect(kind(after, NotificationKind.morningReminder)!.at, ist(2026, 11, 23, 8));
      expect(after.first.fingerprint, isNot(before.first.fingerprint));
    });

    test('bookingReminders off removes reminders and review prompts', () {
      final l = run([
        bk(start: ist(2026, 11, 21, 16, 30)),
        bk(id: 'b2', status: BookingStatus.completed, start: ist(2026, 11, 20, 16, 30)),
      ], now: now, prefs: const NotificationPrefs(bookingReminders: false, offers: false));
      expect(l, isEmpty);
    });

    test('booking timezone is honoured when present (Asia/Dubai, +4)', () {
      final start = DateTime.utc(2026, 11, 21, 12); // 16:00 Dubai
      final l = run([bk(start: start, timezone: 'Asia/Dubai')], now: now);
      expect(kind(l, NotificationKind.morningReminder)!.at, DateTime.utc(2026, 11, 21, 4));
      expect(kind(l, NotificationKind.morningReminder)!.title, 'Today, 4:00 PM at Golden Scissors');
    });

    test('device time zone does not matter: local and UTC "now" give the same plan', () {
      final b = [bk(start: ist(2026, 11, 21, 16, 30))];
      final a = run(b, now: now.toUtc());
      final c = run(b, now: now.toLocal());
      expect(c.map((e) => e.fingerprint), a.map((e) => e.fingerprint));
      // Wall times come from the salon zone, not the device zone.
      expect(a.first.title, contains('4:30 PM'));
    });
  });

  group('review prompt', () {
    test('2 hours after the end of a completed, unreviewed visit', () {
      final l = run([bk(status: BookingStatus.completed, start: ist(2026, 11, 20, 17), minutes: 50)],
          now: now, prefs: const NotificationPrefs(offers: false));
      final r = kind(l, NotificationKind.reviewPrompt)!;
      expect(r.at, ist(2026, 11, 20, 19, 50));
      expect(r.title, 'How was your visit to Golden Scissors?');
      expect(r.body, 'Rate it in a few seconds. It helps other customers.');
      expect(r.payload, 'review:b1');
      expect(r.actionLabel, 'Rate visit');
    });

    test('reviewed visit or past prompt time: no prompt', () {
      expect(
          kind(
              run([bk(status: BookingStatus.completed, start: ist(2026, 11, 20, 17), reviewed: true)],
                  now: now),
              NotificationKind.reviewPrompt),
          isNull);
      expect(
          kind(run([bk(status: BookingStatus.completed, start: ist(2026, 11, 20, 12))], now: now),
              NotificationKind.reviewPrompt),
          isNull);
    });
  });

  group('promo nudge', () {
    // Last visit ended 1 Nov 2026 12:00 IST.
    final visit = bk(id: 'v1', status: BookingStatus.completed, start: ist(2026, 11, 1, 11, 10), reviewed: true);
    final soon = ist(2026, 11, 2, 10);

    test('28 days later, follow-up 7 days after, then stop; copy and action', () {
      final l = run([visit], now: soon);
      final a = kind(l, NotificationKind.promoNudge)!;
      final b = kind(l, NotificationKind.promoFollowUp)!;
      expect(a.at, ist(2026, 11, 29, 12));
      expect(b.at, ist(2026, 12, 6, 12));
      expect(a.title, 'Time for a fresh trim?');
      expect(a.body,
          'It has been 4 weeks since your visit to Golden Scissors. Book your next slot in seconds.');
      expect(b.body, contains('5 weeks'));
      expect(a.payload, 'book');
      expect(a.actionLabel, 'Book now');
      expect(a.channel, NotificationChannelKind.offers);
      expect(l.where((e) => e.channel == NotificationChannelKind.offers), hasLength(2));
      // After both times have passed nothing more is planned.
      expect(run([visit], now: ist(2026, 12, 7, 12)), isEmpty);
    });

    test('offers off removes every nudge', () {
      expect(run([visit], now: soon, prefs: const NotificationPrefs(offers: false)), isEmpty);
    });

    test('an upcoming confirmed booking blocks nudges', () {
      final l = run([visit, bk(id: 'b9', start: ist(2026, 12, 20, 11))], now: soon,
          prefs: const NotificationPrefs(bookingReminders: false));
      expect(l, isEmpty);
    });

    test('quiet hours: late evening shifts to 09:00 next day, early morning to 09:00 same day', () {
      final late = bk(id: 'v2', status: BookingStatus.completed, start: ist(2026, 11, 1, 20, 40), reviewed: true);
      final early = bk(id: 'v3', status: BookingStatus.completed, start: ist(2026, 11, 1, 5, 10), reviewed: true);
      expect(kind(run([late], now: soon), NotificationKind.promoNudge)!.at, ist(2026, 11, 30, 9));
      expect(kind(run([early], now: soon), NotificationKind.promoNudge)!.at, ist(2026, 11, 29, 9));
      // 19:59 stays, 20:00 shifts.
      final edge = bk(id: 'v4', status: BookingStatus.completed, start: ist(2026, 11, 1, 19, 9), reviewed: true);
      expect(kind(run([edge], now: soon), NotificationKind.promoNudge)!.at, ist(2026, 11, 29, 19, 59));
      final edge2 = bk(id: 'v5', status: BookingStatus.completed, start: ist(2026, 11, 1, 19, 10), reviewed: true);
      expect(kind(run([edge2], now: soon), NotificationKind.promoNudge)!.at, ist(2026, 11, 30, 9));
    });

    test('cap: at most 1 promo per 7 days (history pushes the nudge later)', () {
      final h = [ist(2026, 11, 26, 12)];
      final a = kind(run([visit], now: soon, history: h), NotificationKind.promoNudge)!;
      expect(a.at.isBefore(ist(2026, 12, 3, 12)), isFalse);
      expect(a.at.difference(h.first) >= const Duration(days: 7), isTrue);
    });

    test('cap: at most 3 promos per 30 days', () {
      final h = [ist(2026, 11, 5, 12), ist(2026, 11, 13, 12), ist(2026, 11, 21, 12)];
      final l = run([visit], now: soon, history: h);
      final a = kind(l, NotificationKind.promoNudge)!;
      final all = [...h, ...l.map((e) => e.at)]..sort();
      for (final t in all) {
        final in30 = all.where((x) => x.isAfter(t.subtract(const Duration(days: 30))) && !x.isAfter(t));
        final in7 = all.where((x) => x.isAfter(t.subtract(const Duration(days: 7))) && !x.isAfter(t));
        expect(in30.length, lessThanOrEqualTo(3), reason: 'at $t');
        expect(in7.length, 1, reason: 'at $t');
      }
      expect(a.at.isAfter(ist(2026, 12, 5, 12)), isTrue); // 5 Nov + 30 days
      final w = SalonZone.kolkata.wall(a.at);
      expect(w.hour >= 9 && w.hour < 20, isTrue);
    });

    test('nudge already delivered (in history) is not repeated; follow-up still comes', () {
      final l = run([visit], now: ist(2026, 11, 30, 10), history: [ist(2026, 11, 29, 12)]);
      expect(kind(l, NotificationKind.promoNudge), isNull);
      expect(kind(l, NotificationKind.promoFollowUp)!.at, ist(2026, 12, 6, 12));
    });

    test('lastVisitOf picks the latest completed visit', () {
      final older = bk(id: 'old', status: BookingStatus.completed, start: ist(2026, 10, 1, 11));
      final v = NotificationPlanner.lastVisitOf([older, visit, bk(id: 'x', start: ist(2026, 12, 1, 11))])!;
      expect(v.bookingId, 'v1');
    });
  });

  test('ids are stable per booking and kind, and distinct across kinds', () {
    final a = NotificationPlanner.stableId('b1|2h');
    expect(NotificationPlanner.stableId('b1|2h'), a);
    expect(NotificationPlanner.stableId('b1|morning'), isNot(a));
    expect(NotificationPlanner.stableId('b2|2h'), isNot(a));
    expect(a, greaterThanOrEqualTo(0));
    expect(a, lessThanOrEqualTo(0x7fffffff));
  });

  test('prefs default to on and round-trip', () {
    const d = NotificationPrefs();
    expect(d.bookingReminders, isTrue);
    expect(d.offers, isTrue);
    final p = NotificationPrefs.fromJson(d.copyWith(offers: false).toJson());
    expect(p.offers, isFalse);
    expect(p.bookingReminders, isTrue);
  });
}
