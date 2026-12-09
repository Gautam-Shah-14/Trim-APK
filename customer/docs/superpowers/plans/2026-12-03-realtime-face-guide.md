# Real-time Camera Face Guide — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace Style Studio's static photo upload with a live camera screen that guides users in real-time and auto-captures when face quality conditions are met.

**Architecture:** Camera preview with oval overlay, sampling frames every 500ms via method channel to MediaPipe Face Landmarker (IMAGE mode). A state machine tracks quality gate results and auto-captures after 3 consecutive passing frames (~1.5s stability). Captured frame feeds into the existing `StyleStudioController.analyze(path)` pipeline.

**Tech Stack:** Flutter + GetX, `camera` package (^0.11.1), Kotlin method channel, MediaPipe Face Landmarker (bundled model, IMAGE mode).

**Spec:** `docs/superpowers/specs/2026-12-03-realtime-face-guide-design.md`

## Global Constraints

- Flutter SDK ^3.13.0, GetX ^4.7.3
- All face processing on-device only — photos never uploaded
- No secrets in app code; non-secret `--dart-define`s only
- Brand tokens: amber `#FFB808`, ink `#1A1608`, amber-deep `#8A5F00`
- Existing "Choose from gallery" and "I know my face shape" flows must remain unchanged
- Camera permission already declared in AndroidManifest
- Commit footer: `Co-Authored-By: Claude Opus 4.6 <noreply@anthropic.com>`

## Review Focus

1. **Camera not released on dispose:** If `CameraGuideController.onClose()` doesn't stop the timer and dispose the camera controller, the camera stays locked. Test: dispose controller → verify no camera resource leak.
2. **Frame sampling during auto-capture:** If a new sample fires while the high-res capture is in progress, it could reset the stable state. Test: mock capture delay → verify no state regression during capture.
3. **Gallery flow regression:** The existing `pick(camera: false)` path through `StyleStudioController` must still work. Test: existing gallery flow unchanged after adding camera guide.
4. **Kotlin channel returns null/error on corrupt frame:** If the JPEG bytes are corrupt, `detectFromBytes` should return `faceCount: 0`, not throw. Test: send empty byte array → verify graceful fallback.
5. **Concurrent method channel calls:** If the 500ms timer fires before the previous detection completes, two calls could race. Test: verify the controller skips a sample when one is already in-flight.

---

### Task 1: Kotlin — Add `detectFromBytes` to FaceLandmarkerHelper and MainActivity

**Files:**
- Modify: `android/app/src/main/kotlin/com/tokenburners/trim/FaceLandmarkerHelper.kt`
- Modify: `android/app/src/main/kotlin/com/tokenburners/trim/MainActivity.kt`

**Interfaces:**
- Consumes: Existing `FaceLandmarkerHelper.detect(path: String): Map<String, Any>`
- Produces: `FaceLandmarkerHelper.detectFromBytes(jpegBytes: ByteArray): Map<String, Any>` — same return shape as `detect()`: `{faceCount: Int, width: Int, height: Int, landmarks: List<Float>?}`. Method channel name: `"detectFromBytes"`, argument key: `"bytes"` (ByteArray via FlutterStandardMethodCodec).

- [ ] **Step 1: Add `detectFromBytes(jpegBytes: ByteArray): Map<String, Any>` to `FaceLandmarkerHelper.kt`**

Same logic as `detect()` but uses `BitmapFactory.decodeByteArray(jpegBytes, 0, jpegBytes.size)` instead of `decodeFile`. Returns `mapOf("faceCount" to 0, "width" to 0, "height" to 0)` if bitmap is null.

- [ ] **Step 2: Register `"detectFromBytes"` method in `MainActivity.kt`**

Add a new `when` branch in the method call handler:
```kotlin
"detectFromBytes" -> {
    val bytes = call.argument<ByteArray>("bytes")
    if (bytes == null) { result.error("INVALID_ARG", "Missing 'bytes'", null); return@setMethodCallHandler }
    try {
        if (helper == null) helper = FaceLandmarkerHelper(this@MainActivity)
        result.success(helper!!.detectFromBytes(bytes))
    } catch (e: Exception) {
        result.error("DETECTION_FAILED", e.message, e.stackTraceToString())
    }
}
```

- [ ] **Step 3: Verify build compiles**

Run: `cd android && ./gradlew assembleDebug` (or verify via `flutter build apk --debug`)
Expected: BUILD SUCCESSFUL

- [ ] **Step 4: Commit**

```bash
git add android/app/src/main/kotlin/com/tokenburners/trim/FaceLandmarkerHelper.kt android/app/src/main/kotlin/com/tokenburners/trim/MainActivity.kt
git commit -m "feat(studio): add detectFromBytes method channel for frame-by-frame face detection"
```

---

### Task 2: Flutter — Add `camera` dependency and `analyzeBytes` to `MediaPipeFaceAnalysisService`

**Files:**
- Modify: `pubspec.yaml` — add `camera: ^0.11.1`
- Modify: `lib/services/services.dart` — add `analyzeBytes` method

**Interfaces:**
- Consumes: Task 1's `"detectFromBytes"` method channel
- Produces: `MediaPipeFaceAnalysisService.analyzeBytes(Uint8List jpegBytes, double imageWidth, double imageHeight): Future<FaceAnalysis>` — same return type as `analyze()`.

- [ ] **Step 1: Add `camera: ^0.11.1` to `pubspec.yaml` dependencies**

Add after the `image_picker` line.

- [ ] **Step 2: Run `flutter pub get`**

Expected: No dependency conflicts.

- [ ] **Step 3: Add `analyzeBytes` method to `MediaPipeFaceAnalysisService` in `lib/services/services.dart`**

```dart
Future<FaceAnalysis> analyzeBytes(Uint8List jpegBytes, double imageWidth, double imageHeight) async {
  double? brightness;
  // Skip brightness for frame samples (cost not worth it at 500ms intervals)

  final result = await _channel.invokeMapMethod<String, dynamic>(
      'detectFromBytes', {'bytes': jpegBytes});
  if (result == null) {
    return FaceAnalysis(faceCount: 0, imageWidth: imageWidth, imageHeight: imageHeight);
  }
  final faceCount = result['faceCount'] as int;
  if (faceCount == 0 || result['landmarks'] == null) {
    return FaceAnalysis(faceCount: faceCount, imageWidth: imageWidth, imageHeight: imageHeight);
  }
  FaceLandmarks? lm;
  if (faceCount == 1) {
    final raw = (result['landmarks'] as List).cast<double>();
    final count = raw.length ~/ 3;
    final pts = List<Pt>.generate(count, (i) => Pt(raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2]));
    if (pts.length >= 468) lm = FaceLandmarks.fromMesh(pts);
  }
  return FaceAnalysis(faceCount: faceCount, landmarks: lm, imageWidth: imageWidth, imageHeight: imageHeight);
}
```

Also add the abstract method `Future<FaceAnalysis> analyzeBytes(Uint8List jpegBytes, double imageWidth, double imageHeight);` to the `FaceAnalysisService` abstract class.

- [ ] **Step 4: Run `flutter analyze`**

Expected: No issues.

- [ ] **Step 5: Commit**

```bash
git add pubspec.yaml pubspec.lock lib/services/services.dart
git commit -m "feat(studio): add camera dep and analyzeBytes for frame-by-frame detection"
```

---

### Task 3: Relax quality gate `maxYawOffset`

**Files:**
- Modify: `lib/studio/face_shape.dart:239` — change `maxYawOffset` default from `0.12` to `0.15`
- Test: `test/face_shape_test.dart` (update any test that asserts on the old threshold)

**Interfaces:**
- Consumes: `QualityGate` class
- Produces: Same `QualityGate` with relaxed default

- [ ] **Step 1: Change `maxYawOffset` default from `0.12` to `0.15` in `QualityGate` constructor**

Line 239 of `lib/studio/face_shape.dart`.

- [ ] **Step 2: Check existing tests**

Run: `flutter test test/face_shape_test.dart`
Fix any test that hardcodes the old `0.12` threshold.

- [ ] **Step 3: Commit**

```bash
git add lib/studio/face_shape.dart test/face_shape_test.dart
git commit -m "fix(studio): relax maxYawOffset to 0.15 for natural head positions"
```

---

### Task 4: Camera Guide Controller — state machine and frame sampling

**Files:**
- Create: `lib/features/studio/camera_guide_controller.dart`

**Interfaces:**
- Consumes: `MediaPipeFaceAnalysisService.analyzeBytes()` (Task 2), `QualityGate.evaluate()`, `CameraController` from `camera` package
- Produces: `CameraGuideController` with observables: `guideState` (Rx enum), `guidanceMessage` (RxString), `ovalColor` (Rx Color), and method `startScanning()`, `dispose()`. After auto-capture, calls a callback `onCaptured(String filePath)`.

States enum `GuideState`: `initializing`, `scanning`, `guiding`, `stable`, `capturing`, `done`, `failed`.

- [ ] **Step 1: Create `lib/features/studio/camera_guide_controller.dart`**

```dart
class CameraGuideController extends GetxController {
  final MediaPipeFaceAnalysisService analyzer;
  final QualityGate gate;
  final void Function(String path) onCaptured;

  CameraGuideController({required this.analyzer, required this.gate, required this.onCaptured});

  late CameraController camera;
  final guideState = GuideState.initializing.obs;
  final guidanceMessage = ''.obs;
  final stableCount = 0.obs;
  Timer? _sampleTimer;
  bool _sampling = false; // guard against concurrent channel calls

  static const _sampleInterval = Duration(milliseconds: 500);
  static const _stableThreshold = 3;
}
```

Key methods:

- `Future<void> initCamera()` — find back camera via `availableCameras()`, create `CameraController(ResolutionPreset.medium)`, initialize, set state to `scanning`, start `_sampleTimer`.
- `Future<void> _sampleFrame()` — if `_sampling` or state is `capturing`/`done`, return. Set `_sampling = true`. Call `camera.takePicture()` → read bytes → `analyzer.analyzeBytes()` → `gate.evaluate()`. Map quality issues to guidance message (use the mapping from the spec). If passed: increment `stableCount`, if `>= _stableThreshold` → call `_capture()`. If failed: reset `stableCount` to 0, update guidance. Set `_sampling = false`.
- `Future<void> _capture()` — set state `capturing`. `camera.takePicture()` → `onCaptured(xFile.path)`. Set state `done`.
- `void onClose()` — cancel `_sampleTimer`, dispose `camera`, call `analyzer.dispose()`.

Guidance mapping:
```dart
String _guidanceFor(QualityReport report) {
  if (report.issues.isEmpty) return 'Hold still...';
  final i = report.issues.first;
  return switch (i) {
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
```

- [ ] **Step 2: Run `flutter analyze`**

Expected: No issues.

- [ ] **Step 3: Commit**

```bash
git add lib/features/studio/camera_guide_controller.dart
git commit -m "feat(studio): add CameraGuideController with frame sampling state machine"
```

---

### Task 5: Camera Guide Page — oval overlay and guidance UI

**Files:**
- Create: `lib/features/studio/camera_guide_page.dart`

**Interfaces:**
- Consumes: `CameraGuideController` (Task 4) — `guideState`, `guidanceMessage`, `stableCount`, `camera`
- Produces: `CameraGuidePage` widget, navigable from studio intro

- [ ] **Step 1: Create `lib/features/studio/camera_guide_page.dart`**

Layout (top to bottom):
1. Full-screen `CameraPreview(controller.camera)` as background
2. `CustomPaint` overlay: semi-transparent black (#000 at 0.6 opacity) with an oval cutout in the center (width = 70% of screen width, height = width × 1.4, vertically centered offset up by 10% for forehead room)
3. Oval border: 2px stroke, color from `controller.guideState` — amber when `guiding`/`scanning`, green (`#4CAF50`) when `stable`/`capturing`
4. Below oval: guidance text from `controller.guidanceMessage`, white, 16px, centered
5. Below text: when `stable`, show "●●●" dots filling in as `stableCount` increases (1/3, 2/3, 3/3)
6. Bottom bar: manual shutter button (white circle, 64px), tappable to force-capture. Back button on left.
7. Top-left: privacy note icon (lock) with "On-device only" text, white, small

The `CustomPainter` for the oval cutout:
```dart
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
    // Dark overlay with oval hole
    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(ovalRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, Paint()..color = const Color(0x99000000));
    // Oval border
    canvas.drawOval(ovalRect, Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5);
  }
}
```

- [ ] **Step 2: Run `flutter analyze`**

Expected: No issues.

- [ ] **Step 3: Commit**

```bash
git add lib/features/studio/camera_guide_page.dart
git commit -m "feat(studio): add CameraGuidePage with oval overlay and guidance UI"
```

---

### Task 6: Integration — wire camera guide into studio flow

**Files:**
- Modify: `lib/features/studio/studio_page.dart` — add "Scan your face" button to `_Intro`
- Modify: `lib/features/studio/style_studio_controller.dart` — add `analyzeFromCapture(String path)` method
- Modify: `lib/app/routes.dart` — add `cameraGuide` route
- Modify: `lib/app/deps.dart` — no permanent registration needed; controller created in route binding

**Interfaces:**
- Consumes: `CameraGuidePage` (Task 5), `CameraGuideController` (Task 4), `StyleStudioController.analyze(path)` (existing)
- Produces: Full end-to-end flow: Intro → Camera Guide → auto-capture → face shape result → hairstyles

- [ ] **Step 1: Add route `cameraGuide = '/camera-guide'` to `Routes` class in `lib/app/routes.dart`**

Add `GetPage` with binding that creates `CameraGuideController`:
```dart
GetPage(
  name: Routes.cameraGuide,
  page: () => const CameraGuidePage(),
  binding: BindingsBuilder(() {
    Get.put(CameraGuideController(
      analyzer: MediaPipeFaceAnalysisService(),
      gate: const QualityGate(),
      onCaptured: (path) {
        Get.back(); // close camera guide
        Get.find<StyleStudioController>().analyze(path);
      },
    ));
  }),
),
```

- [ ] **Step 2: Add "Scan your face" button to `_Intro` in `studio_page.dart`**

Insert before the existing "Take a photo" button:
```dart
FilledButton.icon(
  onPressed: () => Get.toNamed(Routes.cameraGuide),
  icon: const Icon(Icons.face_retouching_natural),
  label: const Text('Scan your face'),
),
const SizedBox(height: TrimSpace.s2),
Text('Real-time guided capture', style: t.bodySmall?.copyWith(color: p.inkMuted)),
const SizedBox(height: TrimSpace.s3),
```

Change existing "Take a photo" to `OutlinedButton.icon` (demote it since scan is primary).

- [ ] **Step 3: Add import for `CameraGuidePage` and `CameraGuideController` in `routes.dart`**

- [ ] **Step 4: Run `flutter analyze`**

Expected: No issues.

- [ ] **Step 5: Build and manually verify flow**

Run: `flutter build apk --debug --dart-define=API_BASE_URL=https://trim-tokenburners-api.onrender.com/v1`
Expected: BUILD SUCCESSFUL. Install on device, open Style Studio, tap "Scan your face", see camera preview with oval overlay, guidance text updates as face moves.

- [ ] **Step 6: Commit**

```bash
git add lib/features/studio/studio_page.dart lib/features/studio/style_studio_controller.dart lib/app/routes.dart
git commit -m "feat(studio): wire camera guide into studio flow with route and intro button"
```

---

### Task 7: Polish — edge cases and cleanup

**Files:**
- Modify: `lib/features/studio/camera_guide_controller.dart` — handle permission denied, camera error
- Modify: `lib/features/studio/camera_guide_page.dart` — loading state, error state

**Interfaces:**
- Consumes: All prior tasks
- Produces: Production-ready camera guide

- [ ] **Step 1: Handle camera permission denied in `CameraGuideController.initCamera()`**

If `availableCameras()` returns empty or `camera.initialize()` throws `CameraException`, set `guideState = GuideState.failed`, set `guidanceMessage = 'Camera permission needed. Check app settings.'`

- [ ] **Step 2: Add loading/error states to `CameraGuidePage`**

When `guideState == initializing`: show centered `CircularProgressIndicator` with "Starting camera...".
When `guideState == failed`: show error message with "Go back" button.
When `guideState == done`: show brief green checkmark flash before navigation.

- [ ] **Step 3: Guard `_sampleFrame` against concurrent calls**

The `_sampling` bool in Task 4 handles this. Verify: if `_sampleFrame` is called while `_sampling == true`, it returns immediately.

- [ ] **Step 4: Handle app lifecycle — pause/resume camera**

Add `WidgetsBindingObserver` to `CameraGuidePage` or the controller. On `paused`: stop timer, dispose camera. On `resumed`: reinitialize.

- [ ] **Step 5: Run `flutter analyze` and `flutter test`**

Expected: All pass.

- [ ] **Step 6: Build release APK**

Run: `flutter build apk --release --dart-define=API_BASE_URL=https://trim-tokenburners-api.onrender.com/v1 --dart-define=WEBSITE_URL=https://trim.tokenburners.co.in`
Expected: BUILD SUCCESSFUL.

- [ ] **Step 7: Commit**

```bash
git add lib/features/studio/camera_guide_controller.dart lib/features/studio/camera_guide_page.dart
git commit -m "fix(studio): handle camera errors, lifecycle, and concurrent sampling"
```
