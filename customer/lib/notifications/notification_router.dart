import 'package:get/get.dart';

import '../app/routes.dart';
import '../features/auth/auth_controller.dart';
import '../features/home/shell_page.dart';

/// Opens the right screen for a notification payload: `ticket:<id>`,
/// `review:<id>` (ticket page, which offers "Rate visit") or `book` (Explore).
class NotificationRouter {
  /// Payload waiting until the signed-in shell is on screen (e.g. cold start).
  static String? pending;
  static bool shellReady = false;

  static void handle(String? payload) {
    if (payload == null || payload.isEmpty) return;
    final signedIn = Get.isRegistered<AuthController>() && AuthController.to.isSignedIn;
    if (!shellReady || !signedIn) {
      pending = payload;
      return;
    }
    _open(payload);
  }

  /// Called once the shell is visible.
  static void consumePending() {
    shellReady = true;
    final p = pending;
    pending = null;
    if (p != null) _open(p);
  }

  static void _open(String payload) {
    if (payload == 'book') {
      Get.until((r) => r.settings.name == Routes.home);
      ShellPage.tab.value = 0;
      return;
    }
    final i = payload.indexOf(':');
    if (i <= 0) return;
    final id = payload.substring(i + 1);
    if (id.isEmpty) return;
    Get.toNamed(Routes.ticket, arguments: id);
  }
}
