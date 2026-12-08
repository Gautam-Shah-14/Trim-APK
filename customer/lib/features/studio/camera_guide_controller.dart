import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../services/services.dart';
import '../../studio/face_shape.dart';

enum GuideState { initializing, scanning, guiding, stable, capturing, done, failed }

/// Samples camera frames every 500 ms, runs the on-device quality gate and
/// auto-captures once the face has been good for [_stableThreshold] samples.
class CameraGuideController extends GetxController {
  final MediaPipeFaceAnalysisService analyzer;
  final QualityGate gate;
  final void Function(String path) onCaptured;

  CameraGuideController({required this.analyzer, required this.gate, required this.onCaptured});

  CameraController? camera;
  final guideState = GuideState.initializing.obs;
  final guidanceMessage = ''.obs;
  final ovalColor = Rx<Color>(Colors.white);
  final stableCount = 0.obs;
  Timer? _sampleTimer;
  bool _sampling = false; // guard against concurrent channel calls
  bool _closed = false;

  static const _sampleInterval = Duration(milliseconds: 500);
  static const _stableThreshold = 3;

  Future<void> initCamera() async {
    guideState.value = GuideState.initializing;
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        _fail('Camera permission needed. Check app settings.');
        return;
      }
      final cam = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => cams.first);
      final c = CameraController(cam, ResolutionPreset.medium, enableAudio: false);
      camera = c;
      await c.initialize();
      if (_closed) {
        await c.dispose();
        return;
      }
      guidanceMessage.value = 'Position your face in the oval';
      startScanning();
    } on CameraException catch (_) {
      _fail('Camera permission needed. Check app settings.');
    } catch (_) {
      _fail('Camera unavailable');
    }
  }

  void _fail(String message) {
    if (_closed) return;
    guideState.value = GuideState.failed;
    guidanceMessage.value = message;
  }

  /// App went to background: release the camera.
  Future<void> pauseCamera() async {
    _sampleTimer?.cancel();
    final c = camera;
    camera = null;
    final s = guideState.value;
    if (s != GuideState.done && s != GuideState.failed) {
      guideState.value = GuideState.initializing;
    }
    await c?.dispose();
  }

  /// App returned to foreground: reopen the camera.
  Future<void> resumeCamera() async {
    if (_closed || camera != null) return;
    final s = guideState.value;
    if (s == GuideState.done || s == GuideState.capturing) return;
    await initCamera();
  }

  void startScanning() {
    guideState.value = GuideState.scanning;
    stableCount.value = 0;
    _sampleTimer?.cancel();
    _sampleTimer = Timer.periodic(_sampleInterval, (_) => _sampleFrame());
  }

  bool get _busyOrDone =>
      _sampling ||
      _closed ||
      guideState.value == GuideState.capturing ||
      guideState.value == GuideState.done ||
      guideState.value == GuideState.failed ||
      guideState.value == GuideState.initializing;

  Future<void> _sampleFrame() async {
    final c = camera;
    if (c == null || _busyOrDone) return;
    _sampling = true;
    try {
      final file = await c.takePicture();
      final bytes = await file.readAsBytes();
      final size = c.value.previewSize;
      final a = await analyzer.analyzeBytes(bytes, size?.height ?? 0, size?.width ?? 0);
      if (_closed || guideState.value == GuideState.capturing) return;
      final report = gate.evaluate(
        faceCount: a.faceCount,
        landmarks: a.landmarks,
        imageWidth: a.imageWidth,
        imageHeight: a.imageHeight,
        brightness: a.brightness,
      );
      if (report.passed) {
        stableCount.value++;
        guidanceMessage.value = 'Hold still...';
        ovalColor.value = stableCount.value >= _stableThreshold - 1
            ? const Color(0xFF4CAF50) // green when nearly/fully stable
            : const Color(0xFFFFB808); // amber while building stability
        guideState.value = GuideState.stable;
        if (stableCount.value >= _stableThreshold) {
          _sampleTimer?.cancel();
          await _capture();
        }
      } else {
        stableCount.value = 0;
        guidanceMessage.value = _guidanceFor(report);
        ovalColor.value = Colors.white;
        guideState.value = a.faceCount == 0 ? GuideState.scanning : GuideState.guiding;
      }
    } catch (_) {
      // transient frame/channel error: skip this sample
    } finally {
      _sampling = false;
    }
  }

  Future<void> forceCapture() async {
    if (guideState.value == GuideState.capturing || guideState.value == GuideState.done) return;
    _sampleTimer?.cancel();
    await _capture();
  }

  Future<void> _capture() async {
    final c = camera;
    if (c == null) return;
    guideState.value = GuideState.capturing;
    try {
      final x = await c.takePicture();
      if (_closed) return;
      guideState.value = GuideState.done;
      onCaptured(x.path);
    } catch (_) {
      guideState.value = GuideState.failed;
      guidanceMessage.value = 'Could not capture. Try again.';
    }
  }

  String _guidanceFor(QualityReport report) {
    if (report.issues.isEmpty) return 'Hold still...';
    return switch (report.issues.first) {
      QualityIssue.noFace => 'Position your face in the oval',
      QualityIssue.multipleFaces => 'Only one face, please',
      QualityIssue.notFrontal => 'Look straight at the camera',
      QualityIssue.tilted => 'Keep your head level',
      QualityIssue.tooSmall => 'Move closer',
      QualityIssue.cutOff => 'Move back a little',
      QualityIssue.tooDark => 'Find better lighting',
      QualityIssue.overexposed => 'Avoid direct light on your face',
    };
  }

  @override
  void onClose() {
    _closed = true;
    _sampleTimer?.cancel();
    camera?.dispose();
    analyzer.dispose();
    super.onClose();
  }
}
