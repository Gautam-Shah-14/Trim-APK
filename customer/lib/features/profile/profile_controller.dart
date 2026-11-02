import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/api_exception.dart';
import '../../data/repositories.dart';
import '../../services/services.dart';
import '../auth/auth_controller.dart';

class ThemeController extends GetxController {
  final KeyValueStore store;
  ThemeController(this.store);

  final mode = ThemeMode.system.obs;

  Future<void> load() async {
    final v = await store.read('themeMode');
    mode.value = ThemeMode.values.firstWhere((m) => m.name == v, orElse: () => ThemeMode.system);
  }

  Future<void> set(ThemeMode m) async {
    mode.value = m;
    Get.changeThemeMode(m);
    await store.write('themeMode', m.name);
  }
}

class ProfileController extends GetxController {
  final AuthRepository repo;
  final AuthController auth;
  final PhotoSource photos;
  ProfileController(this.repo, this.auth, this.photos);

  final busy = false.obs;
  final passwordError = RxnString();
  final fieldErrors = <String, String>{}.obs;

  Future<String?> saveName(String name) async {
    busy.value = true;
    try {
      auth.user.value = await repo.updateProfile(fullName: name.trim());
      return null;
    } on ApiException catch (e) {
      return e.message;
    } finally {
      busy.value = false;
    }
  }

  Future<String?> changeAvatar() async {
    busy.value = true;
    try {
      final bytes = await photos.pickAvatar();
      if (bytes == null) return null;
      final id = await repo.uploadAvatar(bytes, 'image/jpeg');
      auth.user.value = await repo.updateProfile(avatarMediaId: id);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Could not use that photo. Choose a smaller image.';
    } finally {
      busy.value = false;
    }
  }

  /// Returns true on success; errors land in [fieldErrors] / [passwordError].
  Future<bool> changePassword(String current, String next) async {
    busy.value = true;
    passwordError.value = null;
    fieldErrors.clear();
    try {
      await repo.changePassword(current, next);
      return true;
    } on ApiException catch (e) {
      passwordError.value = e.message;
      for (final d in e.details) {
        fieldErrors[d.field] = d.issue;
      }
      return false;
    } finally {
      busy.value = false;
    }
  }
}
