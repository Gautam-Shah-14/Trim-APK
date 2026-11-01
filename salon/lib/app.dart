import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'controllers/session_controller.dart';
import 'core/api_client.dart';
import 'core/config.dart';
import 'core/token_store.dart';
import 'data/api_repository.dart';
import 'data/mock_repository.dart';
import 'data/repository.dart';
import 'theme/tokens.dart';
import 'ui/auth_pages.dart';
import 'ui/scope.dart';
import 'ui/shell_page.dart';

/// Dependency wiring. Pass [repo]/[tokens] in tests to use fakes.
class AppDeps {
  static void init({TrimRepository? repo, TokenStore? tokens}) {
    final store = tokens ?? (AppConfig.useMock ? MemoryTokenStore() : SecureTokenStore());
    Get.put<TokenStore>(store, permanent: true);
    late final TrimRepository r;
    if (repo != null) {
      r = repo;
    } else if (AppConfig.useMock) {
      r = MockRepository(latency: const Duration(milliseconds: 250));
    } else {
      final api = ApiClient(
        baseUrl: AppConfig.apiBaseUrl,
        tokens: store,
        onSessionExpired: () => Get.find<SessionController>().onSessionExpired(),
      );
      r = ApiRepository(api);
    }
    Get.put<TrimRepository>(r, permanent: true);
    Get.put(SessionController(r, store, onReset: Scope.reset), permanent: true);
  }
}

class TrimSalonApp extends StatelessWidget {
  const TrimSalonApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Trim Salon',
      debugShowCheckedModeBanner: false,
      theme: TrimTheme.light(),
      darkTheme: TrimTheme.dark(),
      themeMode: ThemeMode.system,
      initialRoute: Routes.boot,
      getPages: [
        GetPage(name: Routes.boot, page: () => const BootPage()),
        GetPage(name: Routes.login, page: () => const LoginPage()),
        GetPage(name: Routes.switcher, page: () => const SalonSwitcherPage()),
        GetPage(name: Routes.shell, page: () => const ShellPage()),
      ],
    );
  }
}
