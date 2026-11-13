import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../app/config.dart';
import '../core/api_client.dart';
import '../core/token_store.dart';
import '../data/remote_repositories.dart';
import '../services/services.dart';
import 'local_notification_scheduler.dart';
import 'notification_service.dart';

/// Periodic (~15 min, Android minimum) background refresh: GET /bookings and
/// reconcile, so reschedules/cancellations made by the salon move or remove
/// reminders even when the app is closed. Needs a network connection.
class BackgroundSync {
  static const uniqueName = 'trim.notifications.sync';
  static const taskName = 'syncBookings';

  static Future<void> init() async {
    if (AppConfig.useMock) return; // fixtures live only in the UI isolate
    await Workmanager().initialize(backgroundSyncDispatcher);
  }

  static Future<void> register() async {
    if (AppConfig.useMock) return;
    await Workmanager().registerPeriodicTask(
      uniqueName,
      taskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  static Future<void> cancel() async {
    if (AppConfig.useMock) return;
    await Workmanager().cancelByUniqueName(uniqueName);
  }
}

@pragma('vm:entry-point')
void backgroundSyncDispatcher() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    final tokens = SecureTokenStore();
    if (await tokens.readRefresh() == null) return true; // signed out
    final api = ApiClient(baseUrl: AppConfig.apiBaseUrl, tokens: tokens);
    final scheduler = LocalNotificationScheduler();
    await scheduler.init();
    final service = NotificationService(
      bookings: RemoteBookingRepository(api),
      store: PrefsStore(),
      scheduler: scheduler,
    );
    try {
      await service.sync();
      return true;
    } catch (_) {
      return false; // WorkManager retries with backoff
    }
  });
}
