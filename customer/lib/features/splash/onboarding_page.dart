import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../auth/auth_controller.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _pc = PageController();
  int _i = 0;

  static const _pages = [
    (Icons.location_on_rounded, 'Find great salons nearby',
        'Browse salons around you, see real prices, services and reviews.'),
    (Icons.event_available_rounded, 'Book a slot in seconds',
        'Pick your services and stylist, hold a time for 5 minutes and confirm. Show your QR at the salon.'),
    (Icons.face_retouching_natural, 'Hairstyle ideas for your face',
        'Style Studio finds your face shape on your phone and suggests cuts. Your photo never leaves the device.'),
  ];

  Future<void> _finish() async {
    await AuthController.to.markOnboarded();
    Get.offAllNamed(Routes.login);
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final last = _i == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: _finish, child: const Text('Skip')),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pc,
              itemCount: _pages.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) {
                final pg = _pages[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: TrimSpace.s6),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      width: 128,
                      height: 128,
                      decoration: BoxDecoration(color: p.amber, shape: BoxShape.circle),
                      child: Icon(pg.$1, size: 64, color: p.onAmber, semanticLabel: pg.$2),
                    ),
                    const SizedBox(height: TrimSpace.s6),
                    Text(pg.$2,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: TrimSpace.s3),
                    Text(pg.$3,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: p.inkMuted)),
                  ]),
                );
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var k = 0; k < _pages.length; k++)
              AnimatedContainer(
                duration: TrimMotion.base,
                margin: const EdgeInsets.all(4),
                width: k == _i ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: k == _i ? p.amberDeep : p.line,
                  borderRadius: TrimRadius.pillAll,
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(TrimSpace.s4),
            child: FilledButton(
              onPressed: last
                  ? _finish
                  : () => _pc.nextPage(duration: TrimMotion.base, curve: TrimMotion.ease),
              child: Text(last ? 'Get started' : 'Next'),
            ),
          ),
        ]),
      ),
    );
  }
}
