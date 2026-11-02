import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:trim/studio/face_shape.dart';

/// Builds synthetic landmarks. Units: cheekbone width = 1.0 * [scale] px.
FaceLandmarks synth({
  required double length,
  required double forehead,
  required double jaw,
  double jawY = 0.80,
  double cheekY = 0.45,
  double yaw = 0,
  double rollDeg = 0,
  double scale = 300,
  double cx = 400,
  double oy = 200,
}) {
  final cos = math.cos(rollDeg * math.pi / 180), sin = math.sin(rollDeg * math.pi / 180);
  final midY = oy + length * scale / 2;
  Pt p(double dx, double fy) {
    final x = cx + dx * scale;
    final y = oy + fy * length * scale;
    final rx = cx + (x - cx) * cos - (y - midY) * sin;
    final ry = midY + (x - cx) * sin + (y - midY) * cos;
    return Pt(rx, ry);
  }

  return FaceLandmarks(
    top: p(0, 0),
    chin: p(0, 1),
    leftCheek: p(-0.5, cheekY),
    rightCheek: p(0.5, cheekY),
    leftJaw: p(-jaw / 2, jawY),
    rightJaw: p(jaw / 2, jawY),
    leftForehead: p(-forehead / 2, 0.12),
    rightForehead: p(forehead / 2, 0.12),
    leftEye: p(-0.36, 0.38),
    rightEye: p(0.36, 0.38),
    noseTip: p(yaw, 0.62),
  );
}

class Spec {
  final double l, f, j, jy;
  const Spec(this.l, this.f, this.j, this.jy);
}

const canonical = <FaceShape, Spec>{
  FaceShape.oval: Spec(1.40, 0.80, 0.70, 0.80),
  FaceShape.round: Spec(1.12, 0.84, 0.80, 0.78),
  FaceShape.square: Spec(1.15, 0.88, 0.88, 0.86),
  FaceShape.heart: Spec(1.35, 0.92, 0.60, 0.80),
  FaceShape.oblong: Spec(1.62, 0.82, 0.78, 0.80),
};

void main() {
  const clf = FaceShapeClassifier();

  group('canonical fixtures', () {
    for (final e in canonical.entries) {
      test('${e.key.label} is classified as ${e.key.label}', () {
        final s = e.value;
        final r = clf.classify(synth(length: s.l, forehead: s.f, jaw: s.j, jawY: s.jy));
        expect(r.shape, e.key, reason: 'scores=${r.scores} ratios L=${r.ratios.lengthToCheek} '
            'F=${r.ratios.foreheadToCheek} J=${r.ratios.jawToCheek} A=${r.ratios.jawAngleDeg}');
        expect(r.confidence, greaterThan(0.5));
      });
    }
  });

  group('robust to small variations', () {
    final rnd = math.Random(42);
    for (final e in canonical.entries) {
      test('${e.key.label} with +/-3% jitter', () {
        final s = e.value;
        var correct = 0;
        const n = 40;
        for (var i = 0; i < n; i++) {
          double j(double v) => v * (1 + (rnd.nextDouble() - 0.5) * 0.06);
          final r = clf.classify(synth(
              length: j(s.l), forehead: j(s.f), jaw: j(s.j), jawY: s.jy,
              scale: 200 + rnd.nextInt(300).toDouble(), cx: 300 + rnd.nextInt(200).toDouble()));
          if (r.shape == e.key) correct++;
        }
        expect(correct / n, greaterThanOrEqualTo(0.9));
      });
    }
  });

  test('scores sum to 1 and confidence equals top score', () {
    final s = canonical[FaceShape.oval]!;
    final r = clf.classify(synth(length: s.l, forehead: s.f, jaw: s.j, jawY: s.jy));
    expect(r.scores.values.fold<double>(0, (a, b) => a + b), closeTo(1, 1e-9));
    expect(r.confidence, r.scores[r.shape]);
    expect(r.runnerUp, isNot(r.shape));
  });

  test('ratios are scale and translation invariant', () {
    final a = FaceRatios.from(synth(length: 1.4, forehead: 0.8, jaw: 0.7, scale: 100, cx: 50));
    final b = FaceRatios.from(synth(length: 1.4, forehead: 0.8, jaw: 0.7, scale: 900, cx: 700));
    expect(a.lengthToCheek, closeTo(b.lengthToCheek, 1e-9));
    expect(a.jawAngleDeg, closeTo(b.jawAngleDeg, 1e-6));
  });

  test('ratios recover the construction parameters', () {
    final r = FaceRatios.from(synth(length: 1.5, forehead: 0.85, jaw: 0.65));
    expect(r.lengthToCheek, closeTo(1.5, 1e-9));
    expect(r.foreheadToCheek, closeTo(0.85, 1e-9));
    expect(r.jawToCheek, closeTo(0.65, 1e-9));
    expect(r.yawOffset, closeTo(0, 1e-9));
    expect(r.rollDeg, closeTo(0, 1e-9));
  });

  test('FaceShape label round trip', () {
    for (final s in FaceShape.values) {
      expect(FaceShapeLabel.fromLabel(s.label), s);
    }
    expect(FaceShapeLabel.fromLabel('triangle'), isNull);
  });

  group('quality gate', () {
    const gate = QualityGate();
    final good = synth(length: 1.4, forehead: 0.8, jaw: 0.7);
    QualityReport run(FaceLandmarks? l, {int faces = 1, double? b = 0.5, double w = 1000, double h = 1000}) =>
        gate.evaluate(faceCount: faces, landmarks: l, imageWidth: w, imageHeight: h, brightness: b);

    test('good frontal face passes', () {
      final q = run(good);
      expect(q.passed, isTrue);
      expect(q.issues, isEmpty);
    });
    test('no face', () {
      expect(run(null, faces: 0).issues, [QualityIssue.noFace]);
      expect(run(null, faces: 1).passed, isFalse);
    });
    test('multiple faces', () {
      final q = run(good, faces: 2);
      expect(q.issues, [QualityIssue.multipleFaces]);
      expect(q.passed, isFalse);
    });
    test('turned head fails (yaw)', () {
      final q = run(synth(length: 1.4, forehead: 0.8, jaw: 0.7, yaw: 0.2));
      expect(q.issues, contains(QualityIssue.notFrontal));
      expect(q.passed, isFalse);
    });
    test('slight yaw within tolerance passes', () {
      expect(run(synth(length: 1.4, forehead: 0.8, jaw: 0.7, yaw: 0.05)).passed, isTrue);
    });
    test('tilted head warns but does not block', () {
      final q = run(synth(length: 1.4, forehead: 0.8, jaw: 0.7, rollDeg: 20));
      expect(q.issues, contains(QualityIssue.tilted));
      expect(q.passed, isTrue);
      expect(q.hasWarnings, isTrue);
    });
    test('face too small blocks', () {
      final q = run(synth(length: 1.4, forehead: 0.8, jaw: 0.7, scale: 100), w: 1000, h: 1000);
      expect(q.issues, contains(QualityIssue.tooSmall));
      expect(q.passed, isFalse);
    });
    test('face cut off at the edge blocks', () {
      final q = run(synth(length: 1.4, forehead: 0.8, jaw: 0.7, oy: 5), w: 1000, h: 1000);
      expect(q.issues, contains(QualityIssue.cutOff));
    });
    test('lighting warnings', () {
      expect(run(good, b: 0.1).issues, contains(QualityIssue.tooDark));
      expect(run(good, b: 0.98).issues, contains(QualityIssue.overexposed));
      expect(run(good, b: 0.1).passed, isTrue);
      expect(run(good, b: null).issues, isEmpty);
    });
  });

  test('meanLuminance', () {
    expect(meanLuminance([0, 0, 0, 255, 0, 0, 0, 255]), 0);
    expect(meanLuminance([255, 255, 255, 255]), closeTo(1, 1e-9));
    expect(meanLuminance(const []), 0);
  });

  test('fromMesh maps the documented indices', () {
    final pts = List.generate(468, (i) => Pt(i.toDouble(), 0));
    final l = FaceLandmarks.fromMesh(pts);
    expect(l.top.x, 10);
    expect(l.chin.x, 152);
    expect(l.leftCheek.x, 234);
    expect(l.rightCheek.x, 454);
    expect(l.noseTip.x, 1);
  });
}
