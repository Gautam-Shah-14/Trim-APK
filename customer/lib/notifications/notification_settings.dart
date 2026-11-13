import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../app/theme.dart';
import '../services/services.dart';
import 'local_notification_scheduler.dart';
import 'notification_planner.dart';
import 'notification_service.dart';

class NotificationSettingsController extends GetxController {
  final NotificationService service;
  final NotificationPermission permission;
  final Future<void> Function()? sendTest;
  NotificationSettingsController(this.service, this.permission, {this.sendTest});

  final prefs = const NotificationPrefs().obs;
  final granted = true.obs;
  final loading = true.obs;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    prefs.value = await service.prefs();
    granted.value = await permission.isGranted();
    loading.value = false;
  }

  Future<void> setReminders(bool v) => _save(prefs.value.copyWith(bookingReminders: v));
  Future<void> setOffers(bool v) => _save(prefs.value.copyWith(offers: v));

  Future<void> _save(NotificationPrefs p) async {
    prefs.value = p;
    try {
      await service.setPrefs(p);
    } catch (_) {
      // Saved locally; reconciling retries on the next app open.
    }
  }

  Future<void> requestPermission() async {
    granted.value = await permission.request() || await permission.isGranted();
  }
}

class NotificationSettingsPage extends StatelessWidget {
  final NotificationSettingsController c;
  final bool showDebugTest;
  const NotificationSettingsPage({super.key, required this.c, this.showDebugTest = kDebugMode});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: Obx(() => ListView(padding: const EdgeInsets.all(TrimSpace.s4), children: [
            if (!c.loading.value && !c.granted.value)
              Container(
                key: const Key('permission-hint'),
                padding: const EdgeInsets.all(TrimSpace.s3),
                margin: const EdgeInsets.only(bottom: TrimSpace.s4),
                decoration: BoxDecoration(color: p.surfaceWarm, borderRadius: TrimRadius.mdAll),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Notifications are off for Trim', style: t.titleSmall),
                  const SizedBox(height: 4),
                  Text('Allow them to get reminders before your visits.', style: t.bodyMedium),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                        onPressed: c.requestPermission, child: const Text('Allow notifications')),
                  ),
                ]),
              ),
            SwitchListTile(
              key: const Key('toggle-reminders'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Booking reminders'),
              subtitle: const Text('The morning of your visit, 2 hours before, and a prompt to rate it'),
              value: c.prefs.value.bookingReminders,
              onChanged: c.setReminders,
            ),
            SwitchListTile(
              key: const Key('toggle-offers'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Offers and suggestions'),
              subtitle: const Text('A nudge when it may be time for your next trim'),
              value: c.prefs.value.offers,
              onChanged: c.setOffers,
            ),
            const SizedBox(height: TrimSpace.s3),
            Text(
              'Reminders are scheduled on your phone and may arrive a few minutes late. '
              'They update in the background when your booking changes.',
              style: t.bodySmall,
            ),
            if (showDebugTest && c.sendTest != null) ...[
              const SizedBox(height: TrimSpace.s4),
              OutlinedButton(
                key: const Key('send-test'),
                onPressed: c.sendTest,
                child: const Text('Send a test notification'),
              ),
            ],
          ])),
    );
  }
}

/// Short explanation shown before the Android permission dialog.
class NotificationRationaleSheet extends StatelessWidget {
  const NotificationRationaleSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(TrimSpace.s4, 0, TrimSpace.s4, TrimSpace.s4),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Icon(Icons.notifications_active_outlined, size: 48, color: context.pal.amberDeep),
          const SizedBox(height: TrimSpace.s3),
          Text('Get a reminder before your visit?',
              style: t.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: TrimSpace.s2),
          Text(
            'We will remind you on the morning of your booking and 2 hours before. '
            'You can turn reminders off any time in Profile.',
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: TrimSpace.s4),
          FilledButton(
            key: const Key('rationale-allow'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Allow notifications'),
          ),
          const SizedBox(height: TrimSpace.s2),
          TextButton(
            key: const Key('rationale-later'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
        ]),
      ),
    );
  }
}

/// After the first confirmed booking: rationale sheet, then the system dialog.
/// Asked once; afterwards the hint lives in Profile > Notifications.
Future<void> maybeAskForNotifications(
    BuildContext context, KeyValueStore store, NotificationPermission permission) async {
  if (await store.read('notif.permissionAsked') == '1') return;
  if (await permission.isGranted()) return;
  await store.write('notif.permissionAsked', '1');
  if (!context.mounted) return;
  final allow = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (_) => const NotificationRationaleSheet(),
  );
  if (allow == true) await permission.request();
}
