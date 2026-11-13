import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/deps.dart';
import '../../notifications/notification_router.dart';
import '../booking/bookings_controller.dart';
import '../booking/bookings_page.dart';
import '../profile/profile_page.dart';
import '../studio/studio_page.dart';
import 'home_page.dart';

/// Bottom-navigation shell: Explore, Style Studio, Bookings, Profile.
class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  /// Switch tab from anywhere (e.g. "Book this style" -> Explore).
  static final tab = 0.obs;

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  @override
  void initState() {
    super.initState();
    Deps.initShell();
    ShellPage.tab.value = 0;
    _life = AppLifecycleListener(onResume: () {
      // Reloading bookings also reconciles local notifications.
      Get.find<BookingsController>().load(silent: true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => NotificationRouter.consumePending());
  }

  AppLifecycleListener? _life;

  @override
  void dispose() {
    _life?.dispose();
    NotificationRouter.shellReady = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final i = ShellPage.tab.value;
      return Scaffold(
        body: IndexedStack(index: i, children: const [
          HomePage(),
          StudioPage(),
          BookingsPage(),
          ProfilePage(),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: i,
          onDestinationSelected: (v) => ShellPage.tab.value = v,
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore),
                label: 'Explore'),
            NavigationDestination(
                icon: Icon(Icons.face_retouching_natural_outlined),
                selectedIcon: Icon(Icons.face_retouching_natural),
                label: 'Style Studio'),
            NavigationDestination(
                icon: Icon(Icons.event_note_outlined),
                selectedIcon: Icon(Icons.event_note),
                label: 'Bookings'),
            NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profile'),
          ],
        ),
      );
    });
  }
}
