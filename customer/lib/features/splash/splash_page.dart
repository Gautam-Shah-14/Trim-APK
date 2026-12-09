import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../auth/auth_controller.dart';

/// Shows the logo while the session is restored, then routes onward.
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});
  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    final minDelay = Future.delayed(const Duration(milliseconds: 700));
    final route = await AuthController.to.bootstrap();
    await minDelay;
    if (mounted) Get.offAllNamed(route);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Image.asset('assets/images/lockup-light.png', height: 48, semanticLabel: 'Trim'),
        ),
      );
}
