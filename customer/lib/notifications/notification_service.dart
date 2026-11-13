import 'dart:convert';

import '../data/models.dart';
import '../data/repositories.dart';
import '../services/services.dart';
import 'notification_planner.dart';
import 'notification_reconciler.dart';

/// Glue: prefs + promo history + bookings -> planner -> reconciler.
class NotificationService {
  final BookingRepository bookings;
  final KeyValueStore store;
  final NotificationScheduler scheduler;
  final DateTime Function() clock;
  late final NotificationReconciler reconciler;

  NotificationService({
    required this.bookings,
    required this.store,
    required this.scheduler,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now {
    reconciler = NotificationReconciler(scheduler, read: store.read, write: store.write);
  }

  static const _prefsKey = 'notif.prefs';
  static const _historyKey = 'notif.promoHistory';
  static const _plannedPromoKey = 'notif.promoPlanned';

  List<Booking>? _lastBookings;

  Future<NotificationPrefs> prefs() async {
    final raw = await store.read(_prefsKey);
    return raw == null
        ? const NotificationPrefs()
        : NotificationPrefs.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
  }

  Future<void> setPrefs(NotificationPrefs p) async {
    await store.write(_prefsKey, jsonEncode(p.toJson()));
    if (_lastBookings != null) {
      await reconcileWith(_lastBookings!);
    } else {
      await sync();
    }
  }

  /// Fetches my bookings (GET /bookings) and reconciles. Used by background sync.
  Future<ReconcileResult> sync() async {
    final page = await bookings.list();
    return reconcileWith(page.items);
  }

  Future<ReconcileResult> reconcileWith(List<Booking> list) async {
    _lastBookings = List.of(list);
    final now = clock().toUtc();
    final history = await _history(now);
    final plan = NotificationPlanner.plan(
      bookings: list,
      lastCompletedVisit: NotificationPlanner.lastVisitOf(list),
      prefs: await prefs(),
      history: history,
      now: now,
    );
    final result = await reconciler.reconcile(plan);
    await store.write(
        _plannedPromoKey,
        jsonEncode({
          for (final n in plan)
            if (n.channel == NotificationChannelKind.offers) '${n.id}': n.at.toIso8601String()
        }));
    return result;
  }

  /// Promo history: promos that were scheduled and whose time has passed are
  /// treated as delivered. Kept for 60 days (caps look back 30).
  Future<List<DateTime>> _history(DateTime now) async {
    final h = <DateTime>[
      for (final s in (jsonDecode(await store.read(_historyKey) ?? '[]') as List))
        DateTime.parse('$s').toUtc()
    ];
    final planned = (jsonDecode(await store.read(_plannedPromoKey) ?? '{}') as Map)
        .map((k, v) => MapEntry('$k', DateTime.parse('$v').toUtc()));
    for (final t in planned.values) {
      if (!t.isAfter(now) && !h.contains(t)) h.add(t);
    }
    h.removeWhere((t) => t.isBefore(now.subtract(const Duration(days: 60))));
    await store.write(_historyKey, jsonEncode(h.map((e) => e.toIso8601String()).toList()));
    return h;
  }

  /// Logout: nothing may fire for the previous account.
  Future<void> clearAll() async {
    _lastBookings = null;
    await reconciler.clearAll();
    await store.write(_plannedPromoKey, '{}');
  }
}
