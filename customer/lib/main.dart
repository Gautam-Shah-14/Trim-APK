import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'app/deps.dart';
import 'app/routes.dart';
import 'app/theme.dart';
import 'features/profile/profile_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Deps.init();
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
