// Pure Dart (no Flutter imports): landmarks -> ratios -> face shape + quality gate.
// Everything here runs on the device; photos are never uploaded.

import 'dart:math' as math;

class Pt {
  final double x, y, z;
  const Pt(this.x, this.y, [this.z = 0]);
  double distanceTo(Pt o) => math.sqrt(math.pow(x - o.x, 2) + math.pow(y - o.y, 2));
  @override
  String toString() => 'Pt($x, $y)';
}

enum FaceShape { oval, round, square, heart, oblong }

extension FaceShapeLabel on FaceShape {
  /// Name as used by the API (`faceShape=Oval`).
  String get label => name[0].toUpperCase() + name.substring(1);

  String get blurb {
    switch (this) {
      case FaceShape.oval:
        return 'Balanced proportions with a gently rounded jaw. Most styles work.';
      case FaceShape.round:
        return 'Width and length are similar with soft angles. Height and angles flatter.';
      case FaceShape.square:
        return 'A strong jaw and similar forehead width. Softer texture balances it.';
      case FaceShape.heart:
        return 'A wider forehead tapering to a narrower chin. Fullness near the jaw balances it.';
      case FaceShape.oblong:
        return 'A longer face with fairly straight sides. Width and fringes add balance.';
    }
  }

  static FaceShape? fromLabel(String s) {
    for (final f in FaceShape.values) {
      if (f.label.toLowerCase() == s.toLowerCase()) return f;
    }
    return null;
  }
}

/// The handful of landmarks the classifier needs. "left/right" are in image space.
class FaceLandmarks {
  final Pt top; // forehead centre (mesh 10)
  final Pt chin; // mesh 152
  final Pt leftCheek, rightCheek; // widest point at cheekbones (mesh 234 / 454)
  final Pt leftJaw, rightJaw; // jaw corners (mesh 172 / 397)
  final Pt leftForehead, rightForehead; // temples (mesh 54 / 284)
  final Pt leftEye, rightEye; // outer eye corners (mesh 33 / 263)
  final Pt noseTip; // mesh 1

  const FaceLandmarks({
    required this.top,
    required this.chin,
    required this.leftCheek,
    required this.rightCheek,
    required this.leftJaw,
    required this.rightJaw,
    required this.leftForehead,
    required this.rightForehead,
    required this.leftEye,
    required this.rightEye,
    required this.noseTip,
  });

  /// Builds from the 468-point ML Kit / MediaPipe face mesh (indexed by point index).
  factory FaceLandmarks.fromMesh(List<Pt> p) {
    assert(p.length >= 468);
    return FaceLandmarks(
      top: p[10],
      chin: p[152],
      leftCheek: p[234],
      rightCheek: p[454],
      leftJaw: p[172],
      rightJaw: p[397],
      leftForehead: p[54],
      rightForehead: p[284],
      leftEye: p[33],
      rightEye: p[263],
      noseTip: p[1],
    );
  }

  Iterable<Pt> get all => [
        top, chin, leftCheek, rightCheek, leftJaw, rightJaw,
        leftForehead, rightForehead, leftEye, rightEye, noseTip
      ];
}

class FaceRatios {
  final double lengthToCheek; // face length / cheekbone width
  final double foreheadToCheek;
  final double jawToCheek;
  final double jawAngleDeg; // mean angle at jaw corners (cheek - jaw - chin)
  final double yawOffset; // |nose offset from cheek midline| / cheek width
  final double rollDeg; // tilt of the eye line

  const FaceRatios({
    required this.lengthToCheek,
    required this.foreheadToCheek,
    required this.jawToCheek,
    required this.jawAngleDeg,
    required this.yawOffset,
    required this.rollDeg,
  });

  static double _angleAt(Pt v, Pt a, Pt b) {
    final ax = a.x - v.x, ay = a.y - v.y, bx = b.x - v.x, by = b.y - v.y;
    final dot = ax * bx + ay * by;
    final m = math.sqrt(ax * ax + ay * ay) * math.sqrt(bx * bx + by * by);
    if (m == 0) return 0;
    return math.acos((dot / m).clamp(-1.0, 1.0)) * 180 / math.pi;
  }

  factory FaceRatios.from(FaceLandmarks l) {
    final cheek = l.leftCheek.distanceTo(l.rightCheek);
    final safe = cheek == 0 ? 1e-9 : cheek;
    final jawAngle = (_angleAt(l.leftJaw, l.leftCheek, l.chin) +
            _angleAt(l.rightJaw, l.rightCheek, l.chin)) /
        2;
    final midX = (l.leftCheek.x + l.rightCheek.x) / 2;
    final eyes = l.leftEye.x <= l.rightEye.x
        ? [l.leftEye, l.rightEye]
        : [l.rightEye, l.leftEye];
    final roll = math.atan2(eyes[1].y - eyes[0].y, eyes[1].x - eyes[0].x) * 180 / math.pi;
    return FaceRatios(
      lengthToCheek: l.top.distanceTo(l.chin) / safe,
      foreheadToCheek: l.leftForehead.distanceTo(l.rightForehead) / safe,
      jawToCheek: l.leftJaw.distanceTo(l.rightJaw) / safe,
      jawAngleDeg: jawAngle,
      yawOffset: (l.noseTip.x - midX).abs() / safe,
      rollDeg: roll,
    );
  }
}

class FaceShapeResult {
  final FaceShape shape;

  /// Probability-like score of the winning shape, 0..1.
  final double confidence;
  final Map<FaceShape, double> scores;
  final FaceRatios ratios;

  const FaceShapeResult(this.shape, this.confidence, this.scores, this.ratios);

  FaceShape get runnerUp {
    final s = scores.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return s[1].key;
  }

  /// Below this the UI nudges the user to double-check / override.
  bool get isUncertain => confidence < 0.5;
}

class _Proto {
  final double length, forehead, jaw, angle;
  const _Proto(this.length, this.forehead, this.jaw, this.angle);
}

/// Rule/prototype based classifier. Each shape has a prototype in
/// (length/cheek, forehead/cheek, jaw/cheek, jaw angle) space; the score is a
/// Gaussian of the weighted distance, normalised across shapes.
///
/// NOTE: prototypes are heuristic (derived from published face-shape guidance and
/// the synthetic fixtures in test/); validate against real faces before relying
/// on the confidence figure. The UI always allows a manual override.
class FaceShapeClassifier {
  const FaceShapeClassifier();

  static const _protos = <FaceShape, _Proto>{
    FaceShape.oval: _Proto(1.40, 0.80, 0.70, 144),
    FaceShape.round: _Proto(1.12, 0.84, 0.80, 137),
    FaceShape.square: _Proto(1.15, 0.88, 0.88, 121),
    FaceShape.heart: _Proto(1.35, 0.92, 0.60, 147),
    FaceShape.oblong: _Proto(1.62, 0.82, 0.78, 142),
  };

  // Spread per feature: smaller means that feature is more decisive.
  static const _sigmaLength = 0.10;
  static const _sigmaForehead = 0.045;
  static const _sigmaJaw = 0.05;
  static const _sigmaAngle = 9.0;

  FaceShapeResult classify(FaceLandmarks l) => classifyRatios(FaceRatios.from(l));

  FaceShapeResult classifyRatios(FaceRatios r) {
    final raw = <FaceShape, double>{};
    for (final e in _protos.entries) {
      final p = e.value;
      final d2 = math.pow((r.lengthToCheek - p.length) / _sigmaLength, 2) +
          math.pow((r.foreheadToCheek - p.forehead) / _sigmaForehead, 2) +
          math.pow((r.jawToCheek - p.jaw) / _sigmaJaw, 2) +
          math.pow((r.jawAngleDeg - p.angle) / _sigmaAngle, 2);
      raw[e.key] = math.exp(-d2 / 2);
    }
    final sum = raw.values.fold<double>(0, (a, b) => a + b);
    final scores = <FaceShape, double>{
      for (final e in raw.entries) e.key: sum == 0 ? 1 / raw.length : e.value / sum
    };
    final best = scores.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return FaceShapeResult(best.key, best.value, scores, r);
  }
}

enum QualityIssue {
  noFace('No face found. Use a clear, front-facing photo.', true),
  multipleFaces('More than one face found. Use a photo of just you.', true),
  notFrontal('Face is turned. Look straight at the camera.', true),
  tilted('Head is tilted. Keep your head level.', false),
  tooSmall('Face is too small. Move closer.', true),
  cutOff('Face is cut off. Keep your whole face in the frame.', true),
  tooDark('Photo is too dark. Face a window or light.', false),
  overexposed('Photo is too bright. Avoid harsh light on your face.', false);

  final String message;

  /// Blocking issues stop the analysis; others only warn.
  final bool blocking;
  const QualityIssue(this.message, this.blocking);
}

class QualityReport {
  final List<QualityIssue> issues;
  const QualityReport(this.issues);
  bool get passed => !issues.any((i) => i.blocking);
  bool get hasWarnings => issues.any((i) => !i.blocking);
}

class QualityGate {
  final double maxYawOffset;
  final double maxRollDeg;
  final double minFaceWidthFraction;
  final double minBrightness;
  final double maxBrightness;

  const QualityGate({
    this.maxYawOffset = 0.15,
    this.maxRollDeg = 12,
    this.minFaceWidthFraction = 0.25,
    this.minBrightness = 0.22,
    this.maxBrightness = 0.92,
  });

  /// [brightness] is mean luminance 0..1 when known.
  QualityReport evaluate({
    required int faceCount,
    FaceLandmarks? landmarks,
    required double imageWidth,
    required double imageHeight,
    double? brightness,
  }) {
    final issues = <QualityIssue>[];
    if (faceCount == 0 || (faceCount == 1 && landmarks == null)) {
      return const QualityReport([QualityIssue.noFace]);
    }
    if (faceCount > 1) return const QualityReport([QualityIssue.multipleFaces]);
    final l = landmarks!;
    final r = FaceRatios.from(l);

    if (r.yawOffset > maxYawOffset) issues.add(QualityIssue.notFrontal);
    if (r.rollDeg.abs() > maxRollDeg) issues.add(QualityIssue.tilted);

    final cheek = l.leftCheek.distanceTo(l.rightCheek);
    if (cheek / imageWidth < minFaceWidthFraction) issues.add(QualityIssue.tooSmall);

    final margin = 0.01;
    final cut = l.all.any((p) =>
        p.x < imageWidth * margin ||
        p.y < imageHeight * margin ||
        p.x > imageWidth * (1 - margin) ||
        p.y > imageHeight * (1 - margin));
    if (cut) issues.add(QualityIssue.cutOff);

    if (brightness != null) {
      if (brightness < minBrightness) issues.add(QualityIssue.tooDark);
      if (brightness > maxBrightness) issues.add(QualityIssue.overexposed);
    }
    return QualityReport(issues);
  }
}

/// Mean luminance (0..1) of RGBA bytes, sampling every [stride]th pixel.
double meanLuminance(List<int> rgba, {int stride = 1}) {
  var sum = 0.0;
  var n = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4 * stride) {
    sum += 0.2126 * rgba[i] + 0.7152 * rgba[i + 1] + 0.0722 * rgba[i + 2];
    n++;
  }
  return n == 0 ? 0 : sum / n / 255;
}
