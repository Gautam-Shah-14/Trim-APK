import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'app/deps.dart';
import 'app/routes.dart';
import 'app/theme.dart';
import 'features/profile/profile_controller.dart';
import 'notifications/background_sync.dart';
import 'notifications/local_notification_scheduler.dart';
import 'notifications/notification_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Deps.init();
  try {
    final launch = await Get.find<LocalNotificationScheduler>()
        .init(onTap: (r) => NotificationRouter.handle(r.payload));
    if (launch?.didNotificationLaunchApp ?? false) {
      NotificationRouter.pending = launch!.notificationResponse?.payload;
    }
    await BackgroundSync.init();
  } catch (_) {
    // Notifications are optional: the app must still start.
  }
  runApp(const TrimApp());
}

class TrimApp extends StatelessWidget {
  const TrimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Trim',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: Get.find<ThemeController>().mode.value,
      initialRoute: Routes.splash,
      getPages: AppPages.pages,
      defaultTransition: Transition.fadeIn,
      transitionDuration: TrimMotion.base,
    );
  }
}
