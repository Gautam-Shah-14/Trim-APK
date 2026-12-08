import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'camera_guide_controller.dart';

/// Live camera preview with an oval face guide. Expects a registered
/// [CameraGuideController]; the caller registers it before navigating.
class CameraGuidePage extends StatefulWidget {
  const CameraGuidePage({super.key});

  @override
  State<CameraGuidePage> createState() => _CameraGuidePageState();
}

class _CameraGuidePageState extends State<CameraGuidePage> {
  late final CameraGuideController c = Get.find<CameraGuideController>();
  late final Future<void> _init = c.initCamera();
  bool _shooting = false;

  Future<void> _manualShutter() async {
    final cam = c.camera;
    if (_shooting || cam == null || !cam.value.isInitialized) return;
    _shooting = true;
    try {
      final x = await cam.takePicture();
      c.onCaptured(x.path);
    } catch (_) {
      c.guidanceMessage.value = 'Could not capture. Try again.';
    } finally {
      _shooting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: FutureBuilder<void>(
        future: _init,
        builder: (context, snap) {
          final cam = c.camera;
          final ready = snap.connectionState == ConnectionState.done &&
              cam != null &&
              cam.value.isInitialized;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (ready)
                ClipRect(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: cam.value.previewSize?.height ?? 1,
                      height: cam.value.previewSize?.width ?? 1,
                      child: CameraPreview(cam),
                    ),
                  ),
                ),
              Obx(() => CustomPaint(painter: _OvalCutoutPainter(c.ovalColor.value))),
              SafeArea(
                child: Column(
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.lock_outline, color: Colors.white, size: 14),
                          SizedBox(width: 6),
                          Text('On-device only',
                              style: TextStyle(color: Colors.white, fontSize: 12)),
                        ]),
                      ),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
              // Guidance sits just below the oval (oval bottom = 0.4h + 0.49w).
              LayoutBuilder(builder: (context, box) {
                final top = box.maxHeight * 0.4 + box.maxWidth * 0.49 + 16;
                return Positioned(
                  top: top,
                  left: 16,
                  right: 16,
                  child: Obx(() => Column(children: [
                        Text(c.guidanceMessage.value,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 16)),
                        const SizedBox(height: 12),
                        if (c.guideState.value == GuideState.stable ||
                            c.guideState.value == GuideState.capturing)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(
                              3,
                              (i) => Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: Icon(
                                  Icons.circle,
                                  size: 14,
                                  color: i < c.stableCount.value
                                      ? const Color(0xFFFFB808)
                                      : Colors.white38,
                                ),
                              ),
                            ),
                          ),
                      ])),
                );
              }),
              SafeArea(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: Stack(alignment: Alignment.center, children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          tooltip: 'Back',
                          icon: const Icon(Icons.arrow_back, color: Colors.white),
                          onPressed: Get.back,
                        ),
                      ),
                      GestureDetector(
                        onTap: _manualShutter,
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OvalCutoutPainter extends CustomPainter {
  final Color borderColor;
  _OvalCutoutPainter(this.borderColor);

  @override
  void paint(Canvas canvas, Size size) {
    final ovalRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.4),
      width: size.width * 0.7,
      height: size.width * 0.7 * 1.4,
    );
    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(ovalRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, Paint()..color = const Color(0x99000000));
    canvas.drawOval(
        ovalRect,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
  }

  @override
  bool shouldRepaint(_OvalCutoutPainter old) => old.borderColor != borderColor;
}
