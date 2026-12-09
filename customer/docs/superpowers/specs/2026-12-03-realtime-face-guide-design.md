# Real-time Camera Face Guide for Style Studio

**Date:** 2026-12-03
**Status:** Approved

## Intent & Why

The current Style Studio flow asks users to upload a static photo, then runs face analysis. If the quality gate fails (face too small, not frontal, poor lighting), the user gets a generic error with no idea what to fix. This frustrates users — the owner tested with their own photo and hit the same wall.

Replace the static upload with a live camera screen that guides the user in real-time and auto-captures when conditions are met, like a face ID enrollment experience.

## Goals

- Real-time visual guidance: oval face frame, instruction text that updates as the user adjusts
- Auto-capture when all quality checks pass for ~1.5s (3 consecutive good frames at 500ms sampling)
- Manual shutter button as fallback
- Works with glasses on (glasses are part of the person's look; hairstyle suggestions should account for them)
- Feeds captured frame into the existing classifier pipeline unchanged
- On-device only — no photo uploaded, same privacy guarantee

## Non-goals

- Glasses detection/removal (explicitly decided against — glasses stay)
- Real-time hairstyle overlay/AR (future feature, not this iteration)
- VIDEO/LIVE_STREAM MediaPipe mode (IMAGE mode on sampled frames is sufficient)
- iOS support (Android only for now)

## Anti-goals

- Draining battery with continuous full-frame processing
- Making the camera screen feel slow or janky
- Breaking the existing "choose from gallery" and "I know my shape" flows

## Constraints

- Flutter customer app, GetX state management
- MediaPipe Face Landmarker via Kotlin method channel (existing)
- `camera` package needed (new dependency)
- Face photos processed on-device only (CLAUDE.md hard rule)
- No secrets in app code

## Approaches Considered

### A. Real-time frame sampling at ~500ms (Chosen)
Camera preview with oval overlay. Every ~500ms, capture a frame, send to MediaPipe via method channel, run quality gate, update guidance text. Auto-capture after 3 consecutive passing frames.

**Why chosen:** Best balance of UX responsiveness and performance. 500ms feels instant for guidance like "move closer" or "center your face". Reuses existing IMAGE-mode MediaPipe setup. No complex video pipeline.

### B. Full real-time frame processing
Every camera frame through MediaPipe in VIDEO mode.

**Why rejected:** Requires rewriting FaceLandmarkerHelper to VIDEO/LIVE_STREAM running mode, much heavier on battery, risk of jank on mid-range phones. Overkill for guidance that updates every 500ms.

### C. Guided capture with post-check
Static oval guide, manual shutter, then run analysis and show specific failure reason.

**Why rejected:** Not the real-time experience the owner wants. Better than today but misses the "face ID enrollment" feel.

## Design

### New files
- `lib/features/studio/camera_guide_page.dart` — camera preview + oval overlay + guidance text + auto-capture
- `lib/features/studio/camera_guide_controller.dart` — frame sampling, quality state machine, capture logic

### Modified files
- `pubspec.yaml` — add `camera: ^0.11.1`
- `android/app/src/main/AndroidManifest.xml` — camera permission (may already exist via image_picker)
- `MainActivity.kt` — add `detectBytes` method to accept JPEG bytes directly (not just file path)
- `FaceLandmarkerHelper.kt` — add `detectBytes(ByteArray)` method
- `style_studio_controller.dart` — new `analyzeFromCapture(String path)` that skips the pick step
- `studio_page.dart` — intro phase gets "Scan your face" button that opens camera guide
- `services.dart` — no change needed (existing service works with captured file path)
- `deps.dart` — wire camera guide controller

### State machine (CameraGuideController)

```
States: initializing → scanning → guiding → stable → capturing → done → failed

initializing: Camera starting up
scanning: Camera live, no face detected yet
guiding: Face detected but quality issues (show specific guidance)
stable: All checks passing, counting consecutive good frames
capturing: 3 good frames reached, taking high-res capture
done: Captured, hand off to classifier
failed: Camera error
```

### Guidance messages (from QualityGate issues)
| Quality issue | Guidance text |
|---|---|
| No face | "Position your face in the oval" |
| Not frontal (yaw) | "Look straight at the camera" |
| Tilted (roll) | "Keep your head level" |
| Too small | "Move closer" |
| Cut off | "Move back a little" |
| Too dark | "Find better lighting" |
| Overexposed | "Avoid direct light on your face" |
| Multiple faces | "Only one face, please" |
| All passing | "Hold still..." (with countdown) |

### Oval overlay
- Semi-transparent dark mask over entire preview
- Clear oval cutout in center (~60% of screen width, ~80% height, vertically centered)
- Oval border: amber when guiding, green when stable
- Guidance text below the oval

### Auto-capture flow
1. Sample frame every 500ms → send JPEG bytes to Kotlin → MediaPipe → quality gate
2. Track consecutive passing frames (need 3 = ~1.5s of stability)
3. On 3rd pass: oval turns green, brief "Capturing..." flash
4. Take full-resolution photo via camera controller
5. Save to temp file, hand path to `StyleStudioController.analyze(path)`
6. Existing classifier + hairstyle flow takes over

### Quality gate relaxation
- `maxYawOffset`: 0.12 → 0.15 (slightly more forgiving for natural head position)
- Keep `minFaceWidthFraction` at 0.25 (camera guide ensures the user is close enough)

### Kept flows
- "Choose from gallery" button remains on intro page
- "Skip: I know my face shape" remains
- Gallery flow still uses existing static analysis
