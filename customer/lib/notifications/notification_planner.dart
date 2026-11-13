// Pure Dart: decides WHICH local notifications should exist right now.
// No plugin imports, no device clock or device time zone: everything is injected.

import 'package:intl/intl.dart';

import '../data/models.dart';

enum NotificationKind { morningReminder, twoHourReminder, reviewPrompt, promoNudge, promoFollowUp }

enum NotificationChannelKind { bookingReminders, offers }

class NotificationPrefs {
  /// Morning-of, 2-hours-before and review prompts.
  final bool bookingReminders;

  /// "Need a trim?" nudges.
  final bool offers;

  const NotificationPrefs({this.bookingReminders = true, this.offers = true});

  NotificationPrefs copyWith({bool? bookingReminders, bool? offers}) => NotificationPrefs(
      bookingReminders: bookingReminders ?? this.bookingReminders, offers: offers ?? this.offers);

  Map<String, dynamic> toJson() => {'bookingReminders': bookingReminders, 'offers': offers};

  factory NotificationPrefs.fromJson(Map<String, dynamic> j) => NotificationPrefs(
      bookingReminders: j['bookingReminders'] != false, offers: j['offers'] != false);
}

/// A salon time zone as a fixed UTC offset. All Trim salons are in India today
/// (Asia/Kolkata, no DST), so a fixed offset is exact for them.
class SalonZone {
  final String name;
  final Duration offset;
  const SalonZone(this.name, this.offset);

  static const kolkata = SalonZone('Asia/Kolkata', Duration(hours: 5, minutes: 30));

  static const _known = <String, Duration>{
    'Asia/Kolkata': Duration(hours: 5, minutes: 30),
    'Asia/Calcutta': Duration(hours: 5, minutes: 30),
    'UTC': Duration.zero,
    'Etc/UTC': Duration.zero,
    'Asia/Dubai': Duration(hours: 4),
    'Asia/Singapore': Duration(hours: 8),
    'Asia/Kathmandu': Duration(hours: 5, minutes: 45),
    'Asia/Dhaka': Duration(hours: 6),
    'Asia/Colombo': Duration(hours: 5, minutes: 30),
  };

  /// Unknown or missing names fall back to [fallback] (Asia/Kolkata by default).
  static SalonZone resolve(String? name, {SalonZone fallback = kolkata}) {
    final o = name == null ? null : _known[name];
    return o == null ? fallback : SalonZone(name!, o);
  }

  /// Wall-clock time in this zone, represented as a UTC-flagged DateTime so the
  /// device time zone can never leak in.
  DateTime wall(DateTime instant) => instant.toUtc().add(offset);

  /// Instant (UTC) for a wall-clock time in this zone.
  DateTime instant(int y, int m, int d, [int h = 0, int min = 0]) =>
      DateTime.utc(y, m, d, h, min).subtract(offset);
}

class LastVisit {
  final String bookingId;
  final String salonName;
  final DateTime endedAt;
  final String? timezone;
  const LastVisit(this.bookingId, this.salonName, this.endedAt, {this.timezone});
}

class PlannedNotification {
  final int id;
  final String key;
  final NotificationKind kind;
  final NotificationChannelKind channel;

  /// Delivery instant (UTC).
  final DateTime at;
  final String title;
  final String body;

  /// Deep link: `ticket:<id>`, `review:<id>` or `book`.
  final String payload;
  final String actionId;
  final String actionLabel;

  const PlannedNotification({
    required this.id,
    required this.key,
    required this.kind,
    required this.channel,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
    required this.actionId,
    required this.actionLabel,
  });

  /// Changes whenever anything visible or the time changes (used to skip no-op reschedules).
  String get fingerprint => '${at.toUtc().toIso8601String()}|$title|$body|$payload';

  @override
  String toString() => 'Planned($key @ ${at.toIso8601String()})';
}

class NotificationPlanner {
  static const morningHour = 8;
  static const morningMinStart = Duration(hours: 10, minutes: 30);
  static const reminderLead = Duration(hours: 2);
  static const reviewDelay = Duration(hours: 2);
  static const nudgeAfter = Duration(days: 28);
  static const followUpAfter = Duration(days: 7);
  static const promoWindowStartHour = 9;
  static const promoWindowEndHour = 20;
  static const promoMinGap = Duration(days: 7);
  static const promoMaxPer30Days = 3;

  /// Stable 31-bit id from a key (FNV-1a), so reconciling is idempotent.
  static int stableId(String key) {
    var h = 0x811c9dc5;
    for (final c in key.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h & 0x7fffffff;
  }

  /// [history] = instants at which promo notifications were already delivered.
  /// [tz] is the zone used for bookings that carry no timezone.
  static List<PlannedNotification> plan({
    required List<Booking> bookings,
    required LastVisit? lastCompletedVisit,
    required NotificationPrefs prefs,
    required List<DateTime> history,
    required DateTime now,
    SalonZone tz = SalonZone.kolkata,
  }) {
    final out = <PlannedNotification>[];
    final nowUtc = now.toUtc();
    bool future(DateTime t) => t.isAfter(nowUtc);

    if (prefs.bookingReminders) {
      for (final b in bookings) {
        final zone = SalonZone.resolve(b.timezone, fallback: tz);
        if (b.status == BookingStatus.confirmed) {
          final start = b.startsAt.toUtc();
          final w = zone.wall(start);
          final tod = Duration(hours: w.hour, minutes: w.minute);
          if (tod >= morningMinStart) {
            final at = zone.instant(w.year, w.month, w.day, morningHour);
            if (future(at)) out.add(_morning(b, at, zone));
          }
          final twoH = start.subtract(reminderLead);
          if (future(twoH)) out.add(_twoHour(b, twoH, zone));
        } else if (b.status == BookingStatus.completed && !b.reviewed) {
          final at = b.endsAt.toUtc().add(reviewDelay);
          if (future(at)) out.add(_review(b, at));
        }
        // held / checked_in / cancelled / no_show / expired: nothing.
      }
    }

    if (prefs.offers && lastCompletedVisit != null) {
      final hasUpcoming = bookings.any(
          (b) => b.status == BookingStatus.confirmed && b.startsAt.toUtc().isAfter(nowUtc));
      if (!hasUpcoming) {
        final v = lastCompletedVisit;
        final zone = SalonZone.resolve(v.timezone, fallback: tz);
        final sent = history.map((e) => e.toUtc()).toList();
        var t = v.endedAt.toUtc().add(nudgeAfter);
        for (final kind in [NotificationKind.promoNudge, NotificationKind.promoFollowUp]) {
          t = _intoWindow(t, zone);
          // A due time that has passed was either delivered (it is in history)
          // or missed: never re-send it later.
          if (future(t)) t = _allowedPromoTime(t, sent, zone);
          if (future(t)) {
            out.add(_nudge(v, kind, t));
            sent.add(t);
          }
          t = t.add(followUpAfter);
        }
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  /// Moves [t] into the 09:00-20:00 local window and past the frequency caps.
  static DateTime _allowedPromoTime(DateTime t, List<DateTime> sent, SalonZone zone) {
    var c = _intoWindow(t, zone);
    for (var i = 0; i < 10; i++) {
      final in7 = sent.where((s) => s.isAfter(c.subtract(promoMinGap)) && !s.isAfter(c)).toList();
      final in30 = sent
          .where((s) => s.isAfter(c.subtract(const Duration(days: 30))) && !s.isAfter(c))
          .toList()
        ..sort();
      DateTime? next;
      if (in7.isNotEmpty) {
        next = in7.reduce((a, b) => a.isAfter(b) ? a : b).add(promoMinGap);
      } else if (in30.length >= promoMaxPer30Days) {
        next = in30[in30.length - promoMaxPer30Days].add(const Duration(days: 30));
      }
      if (next == null) return c;
      c = _intoWindow(next.add(const Duration(minutes: 1)), zone);
    }
    return c;
  }

  static DateTime _intoWindow(DateTime t, SalonZone zone) {
    final w = zone.wall(t);
    if (w.hour < promoWindowStartHour) {
      return zone.instant(w.year, w.month, w.day, promoWindowStartHour);
    }
    if (w.hour >= promoWindowEndHour) {
      return zone.instant(w.year, w.month, w.day + 1, promoWindowStartHour);
    }
    return t;
  }

  static String _time(DateTime wall) => DateFormat('h:mm a', 'en_US').format(wall);

  static String _services(Booking b) =>
      b.items.isEmpty ? 'Your appointment' : b.items.map((e) => e.name).join(', ');

  static String _salon(String? s) => (s == null || s.trim().isEmpty) ? 'the salon' : s.trim();

  static PlannedNotification _morning(Booking b, DateTime at, SalonZone zone) {
    final key = '${b.id}|morning';
    final staff = (b.staffName ?? '').trim();
    return PlannedNotification(
      id: stableId(key),
      key: key,
      kind: NotificationKind.morningReminder,
      channel: NotificationChannelKind.bookingReminders,
      at: at,
      title: 'Today, ${_time(zone.wall(b.startsAt))} at ${_salon(b.salonName)}',
      body: '${_services(b)}${staff.isEmpty ? '' : ' with $staff'}. Show your QR at the counter.',
      payload: 'ticket:${b.id}',
      actionId: 'ticket',
      actionLabel: 'View ticket',
    );
  }

  static PlannedNotification _twoHour(Booking b, DateTime at, SalonZone zone) {
    final key = '${b.id}|2h';
    return PlannedNotification(
      id: stableId(key),
      key: key,
      kind: NotificationKind.twoHourReminder,
      channel: NotificationChannelKind.bookingReminders,
      at: at,
      title: 'In 2 hours: ${_salon(b.salonName)}',
      body: '${_services(b)} at ${_time(zone.wall(b.startsAt))}. Tap to open your ticket.',
      payload: 'ticket:${b.id}',
      actionId: 'ticket',
      actionLabel: 'View ticket',
    );
  }

  static PlannedNotification _review(Booking b, DateTime at) {
    final key = '${b.id}|review';
    return PlannedNotification(
      id: stableId(key),
      key: key,
      kind: NotificationKind.reviewPrompt,
      channel: NotificationChannelKind.bookingReminders,
      at: at,
      title: 'How was your visit to ${_salon(b.salonName)}?',
      body: 'Rate it in a few seconds. It helps other customers.',
      payload: 'review:${b.id}',
      actionId: 'review',
      actionLabel: 'Rate visit',
    );
  }

  static PlannedNotification _nudge(LastVisit v, NotificationKind kind, DateTime at) {
    final key = '${v.bookingId}|${kind == NotificationKind.promoNudge ? 'nudge' : 'nudge2'}';
    final weeks = at.difference(v.endedAt.toUtc()).inDays ~/ 7;
    return PlannedNotification(
      id: stableId(key),
      key: key,
      kind: kind,
      channel: NotificationChannelKind.offers,
      at: at,
      title: 'Time for a fresh trim?',
      body: 'It has been $weeks weeks since your visit to ${_salon(v.salonName)}. '
          'Book your next slot in seconds.',
      payload: 'book',
      actionId: 'book',
      actionLabel: 'Book now',
    );
  }

  /// Most recent completed visit, used for the promo nudge.
  static LastVisit? lastVisitOf(List<Booking> bookings) {
    Booking? best;
    for (final b in bookings) {
      if (b.status != BookingStatus.completed) continue;
      if (best == null || b.endsAt.isAfter(best.endsAt)) best = b;
    }
    return best == null
        ? null
        : LastVisit(best.id, best.salonName ?? '', best.endsAt, timezone: best.timezone);
  }
}
