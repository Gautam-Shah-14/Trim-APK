import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/errors.dart';

/// Where user-visible messages go. Tests replace [UiFeedback.sink].
class UiFeedback {
  static void Function(String message, {bool error}) sink = _default;

  static void _default(String message, {bool error = false}) {
    if (Get.context == null) return;
    Get.snackbar(
      error ? 'Could not complete' : 'Done',
      message,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 4),
    );
  }

  static void info(String m) => sink(m, error: false);
  static void error(String m) => sink(m, error: true);
}

enum LoadStatus { loading, ready, error }

/// Load/refresh state shared by list controllers: skeleton while loading, an
/// error + retry view when nothing is cached, and a "showing saved data"
/// banner when a refresh fails but old data is still on screen.
mixin Loadable on GetxController {
  final status = LoadStatus.loading.obs;
  final loadError = RxnString();
  final stale = false.obs;

  /// Override to say whether cached data exists for stale-while-error behaviour.
  bool get hasData;

  Future<void> runLoad(Future<void> Function() body) async {
    if (!hasData) status.value = LoadStatus.loading;
    try {
      await body();
      status.value = LoadStatus.ready;
      loadError.value = null;
      stale.value = false;
    } catch (e) {
      loadError.value = errorText(e);
      if (hasData) {
        stale.value = true;
        status.value = LoadStatus.ready;
      } else {
        status.value = LoadStatus.error;
      }
      onLoadError(e);
    }
  }

  /// Hook for controllers (e.g. to react to SUBSCRIPTION_INACTIVE).
  void onLoadError(Object e) {}
}
