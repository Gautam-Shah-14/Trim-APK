import 'dart:convert';

import 'notification_planner.dart';

/// What the OS-level scheduler must offer. The real one wraps
/// flutter_local_notifications; tests use an in-memory fake.
abstract class NotificationScheduler {
  Future<Set<int>> pendingIds();
  Future<void> schedule(PlannedNotification n);
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

class ReconcileResult {
  final List<int> scheduled;
  final List<int> cancelled;
  const ReconcileResult(this.scheduled, this.cancelled);
  bool get changedNothing => scheduled.isEmpty && cancelled.isEmpty;
}

/// Makes the pending notifications equal the plan:
/// cancels pending ids not in the plan, schedules new ones and replaces changed ones.
class NotificationReconciler {
  final NotificationScheduler scheduler;
  final Future<String?> Function(String key) read;
  final Future<void> Function(String key, String value) write;

  NotificationReconciler(this.scheduler, {required this.read, required this.write});

  static const _fpKey = 'notif.fingerprints';

  Future<ReconcileResult> reconcile(List<PlannedNotification> plan) async {
    final pending = await scheduler.pendingIds();
    final raw = await read(_fpKey);
    final fps = <String, String>{
      if (raw != null) ...(jsonDecode(raw) as Map).map((k, v) => MapEntry('$k', '$v')),
    };
    final wanted = {for (final n in plan) n.id: n};
    final cancelled = <int>[];
    final scheduled = <int>[];

    for (final id in pending) {
      if (!wanted.containsKey(id)) {
        await scheduler.cancel(id);
        cancelled.add(id);
      }
    }
    for (final n in plan) {
      if (!pending.contains(n.id) || fps['${n.id}'] != n.fingerprint) {
        await scheduler.schedule(n); // same id replaces the old one
        scheduled.add(n.id);
      }
    }
    await write(_fpKey, jsonEncode({for (final n in plan) '${n.id}': n.fingerprint}));
    return ReconcileResult(scheduled, cancelled);
  }

  Future<void> clearAll() async {
    await scheduler.cancelAll();
    await write(_fpKey, '{}');
  }
}
