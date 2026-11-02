import 'dart:typed_data';

import 'package:get/get.dart';

import '../../core/api_exception.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import '../../services/services.dart';
import '../../studio/face_shape.dart';

enum StudioPhase { intro, analyzing, result, failed }

/// Style Studio: photo -> (on-device) face shape -> hairstyle suggestions.
class StyleStudioController extends GetxController {
  final PhotoSource photos;
  final FaceAnalysisService analyzer;
  final HairstyleRepository hairstyles;
  final GallerySaver gallery;
  final FaceShapeClassifier classifier;
  final QualityGate gate;

  StyleStudioController({
    required this.photos,
    required this.analyzer,
    required this.hairstyles,
    required this.gallery,
    this.classifier = const FaceShapeClassifier(),
    this.gate = const QualityGate(),
  });

  final phase = StudioPhase.intro.obs;
  final photoPath = RxnString();
  final report = Rxn<QualityReport>();
  final result = Rxn<FaceShapeResult>();
  final failure = RxnString();

  /// Effective shape (auto result or the user's override).
  final shape = Rxn<FaceShape>();
  final overridden = false.obs;

  /// all | men | women | unisex
  final audience = 'all'.obs;
  final styles = <Hairstyle>[].obs;
  final stylesState = ViewState.loading.obs;
  final stylesError = RxnString();
  final saving = false.obs;

  Future<void> pick({required bool camera}) async {
    String? path;
    try {
      path = await photos.pick(camera: camera);
    } catch (_) {
      failure.value = 'Could not open the ${camera ? 'camera' : 'gallery'}. Check app permissions.';
      phase.value = StudioPhase.failed;
      return;
    }
    if (path == null) return;
    await analyze(path);
  }

  Future<void> analyze(String path) async {
    photoPath.value = path;
    phase.value = StudioPhase.analyzing;
    failure.value = null;
    result.value = null;
    overridden.value = false;
    try {
      final a = await analyzer.analyze(path);
      final q = gate.evaluate(
        faceCount: a.faceCount,
        landmarks: a.landmarks,
        imageWidth: a.imageWidth,
        imageHeight: a.imageHeight,
        brightness: a.brightness,
      );
      report.value = q;
      if (!q.passed) {
        phase.value = StudioPhase.failed;
        return;
      }
      final r = classifier.classify(a.landmarks!);
      result.value = r;
      shape.value = r.shape;
      phase.value = StudioPhase.result;
      await loadStyles();
    } catch (e) {
      failure.value = 'Could not analyse this photo. Try another one.';
      phase.value = StudioPhase.failed;
    }
  }

  /// Skip the photo and choose a shape by hand.
  Future<void> chooseManually(FaceShape s) async {
    photoPath.value = null;
    result.value = null;
    report.value = null;
    overridden.value = true;
    shape.value = s;
    phase.value = StudioPhase.result;
    await loadStyles();
  }

  Future<void> overrideShape(FaceShape s) async {
    if (shape.value == s) return;
    shape.value = s;
    overridden.value = result.value?.shape != s;
    await loadStyles();
  }

  Future<void> setAudience(String a) async {
    audience.value = a;
    await loadStyles();
  }

  Future<void> loadStyles() async {
    final s = shape.value;
    if (s == null) return;
    stylesState.value = ViewState.loading;
    stylesError.value = null;
    try {
      final a = audience.value;
      final lists = <List<Hairstyle>>[];
      if (a == 'all') {
        lists.add(await hairstyles.list(faceShape: s.label));
      } else if (a == 'unisex') {
        lists.add(await hairstyles.list(faceShape: s.label, audience: 'unisex'));
      } else {
        lists.add(await hairstyles.list(faceShape: s.label, audience: a));
        lists.add(await hairstyles.list(faceShape: s.label, audience: 'unisex'));
      }
      final seen = <String>{};
      final merged = <Hairstyle>[];
      for (final l in lists) {
        for (final h in l) {
          if (seen.add(h.id)) merged.add(h);
        }
      }
      styles.assignAll(merged);
      stylesState.value = merged.isEmpty ? ViewState.empty : ViewState.ready;
    } on ApiException catch (e) {
      stylesError.value = e.message;
      stylesState.value = ViewState.error;
    }
  }

  /// Returns null on success or an error message.
  Future<String?> saveLook(Uint8List png, String styleName) async {
    saving.value = true;
    try {
      final safe = styleName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      await gallery.savePng(png, 'trim_look_${safe}_${DateTime.now().millisecondsSinceEpoch}');
      return null;
    } on GallerySaveException catch (e) {
      return e.message;
    } catch (_) {
      return 'Could not save the image.';
    } finally {
      saving.value = false;
    }
  }

  void reset() {
    phase.value = StudioPhase.intro;
    photoPath.value = null;
    result.value = null;
    report.value = null;
    shape.value = null;
    styles.clear();
  }

  @override
  void onClose() {
    analyzer.dispose();
    super.onClose();
  }
}
