import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'notification_planner.dart';
import 'notification_reconciler.dart';

/// Runtime notification permission (Android 13+ POST_NOTIFICATIONS).
abstract class NotificationPermission {
  Future<bool> isGranted();
  Future<bool> request();
}

/// flutter_local_notifications adapter with the Trim notification template.
///
/// Uses AndroidScheduleMode.inexactAllowWhileIdle: no SCHEDULE_EXACT_ALARM
/// permission is needed, so Android may deliver a few minutes late.
class LocalNotificationScheduler implements NotificationScheduler, NotificationPermission {
  final FlutterLocalNotificationsPlugin plugin;
  LocalNotificationScheduler([FlutterLocalNotificationsPlugin? p])
      : plugin = p ?? FlutterLocalNotificationsPlugin();

  static const remindersChannel = AndroidNotificationChannel(
    'booking_reminders',
    'Booking reminders',
    description: 'Reminders before your salon visits and a prompt to rate them.',
    importance: Importance.high,
  );
  static const offersChannel = AndroidNotificationChannel(
    'offers',
    'Offers and suggestions',
    description: 'An occasional nudge when it may be time for your next visit.',
    importance: Importance.defaultImportance,
  );
  static const _amber = Color(0xFFFFB808);
  static bool _tzReady = false;

  /// Must run before scheduling (also in the background isolate).
  Future<NotificationAppLaunchDetails?> init({
    void Function(NotificationResponse r)? onTap,
  }) async {
    if (!_tzReady) {
      tzdata.initializeTimeZones();
      _tzReady = true;
    }
    await plugin.initialize(
      settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_trim')),
      onDidReceiveNotificationResponse: onTap,
    );
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(remindersChannel);
    await android?.createNotificationChannel(offersChannel);
    return plugin.getNotificationAppLaunchDetails();
  }

  static NotificationDetails details(PlannedNotification n) {
    final ch = n.channel == NotificationChannelKind.bookingReminders ? remindersChannel : offersChannel;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        ch.id,
        ch.name,
        channelDescription: ch.description,
        importance: ch.importance,
        priority: ch.importance == Importance.high ? Priority.high : Priority.defaultPriority,
        icon: 'ic_stat_trim',
        largeIcon: const DrawableResourceAndroidBitmap('ic_large_trim'),
        color: _amber,
        subText: 'Trim',
        category: n.channel == NotificationChannelKind.bookingReminders
            ? AndroidNotificationCategory.reminder
            : AndroidNotificationCategory.recommendation,
        styleInformation: BigTextStyleInformation(n.body, contentTitle: n.title, summaryText: 'Trim'),
        actions: [
          AndroidNotificationAction(n.actionId, n.actionLabel, showsUserInterface: true),
        ],
      ),
    );
  }

  @override
  Future<Set<int>> pendingIds() async =>
      (await plugin.pendingNotificationRequests()).map((r) => r.id).toSet();

  @override
  Future<void> schedule(PlannedNotification n) => plugin.zonedSchedule(
        id: n.id,
        scheduledDate: tz.TZDateTime.from(n.at.toUtc(), tz.UTC),
        notificationDetails: details(n),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: n.title,
        body: n.body,
        payload: n.payload,
      );

  @override
  Future<void> cancel(int id) => plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => plugin.cancelAll();

  @override
  Future<bool> isGranted() async =>
      await plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.areNotificationsEnabled() ??
      false;

  @override
  Future<bool> request() async =>
      await plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission() ??
      false;

  /// Debug builds only: shows a sample reminder now.
  Future<void> showTest() => plugin.show(
        id: 1,
        title: 'Today, 4:30 PM at Golden Scissors',
        body: 'Haircut, Beard trim with Aarav. Show your QR at the counter.',
        payload: 'book',
        notificationDetails: details(PlannedNotification(
          id: 1,
          key: 'test',
          kind: NotificationKind.morningReminder,
          channel: NotificationChannelKind.bookingReminders,
          at: DateTime.now().toUtc(),
          title: 'Today, 4:30 PM at Golden Scissors',
          body: 'Haircut, Beard trim with Aarav. Show your QR at the counter.',
          payload: 'book',
          actionId: 'book',
          actionLabel: 'Open Trim',
        )),
      );
}
