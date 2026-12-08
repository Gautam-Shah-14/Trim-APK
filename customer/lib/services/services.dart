import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:gal/gal.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../studio/face_shape.dart';

/// Small platform wrappers behind interfaces so controllers stay testable.

abstract class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class PrefsStore implements KeyValueStore {
  @override
  Future<String?> read(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);
  @override
  Future<void> write(String key, String value) async =>
      (await SharedPreferences.getInstance()).setString(key, value);
}

class MemoryStore implements KeyValueStore {
  final Map<String, String> data = {};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

// ---------------------------------------------------------------- location

enum LocationStatus { ok, denied, deniedForever, serviceOff, error }

class LocationResult {
  final LocationStatus status;
  final double? lat, lng;
  const LocationResult(this.status, [this.lat, this.lng]);
  bool get ok => status == LocationStatus.ok;
}

abstract class LocationService {
  Future<LocationResult> current();
}

class GeolocatorLocationService implements LocationService {
  @override
  Future<LocationResult> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationResult(LocationStatus.serviceOff);
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) {
        return const LocationResult(LocationStatus.denied);
      }
      if (perm == LocationPermission.deniedForever) {
        return const LocationResult(LocationStatus.deniedForever);
      }
      final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 10)));
      return LocationResult(LocationStatus.ok, p.latitude, p.longitude);
    } catch (_) {
      return const LocationResult(LocationStatus.error);
    }
  }
}

/// Manual city fallback when location is unavailable.
class CityCenter {
  final String name;
  final double lat, lng;
  const CityCenter(this.name, this.lat, this.lng);
}

const cityCenters = <CityCenter>[
  CityCenter('Mumbai', 19.0760, 72.8777),
  CityCenter('Delhi', 28.6139, 77.2090),
  CityCenter('Bengaluru', 12.9716, 77.5946),
  CityCenter('Hyderabad', 17.3850, 78.4867),
  CityCenter('Chennai', 13.0827, 80.2707),
  CityCenter('Kolkata', 22.5726, 88.3639),
  CityCenter('Pune', 18.5204, 73.8567),
  CityCenter('Ahmedabad', 23.0225, 72.5714),
  CityCenter('Jaipur', 26.9124, 75.7873),
  CityCenter('Lucknow', 26.8467, 80.9462),
];

// ------------------------------------------------------------------ photos

abstract class PhotoSource {
  /// Returns a path to an upright, downscaled JPEG, or null if cancelled.
  Future<String?> pick({required bool camera});

  /// Pick + compress to at most [maxBytes] for avatar upload.
  Future<Uint8List?> pickAvatar({int maxBytes = 190 * 1024});
}

class ImagePickerPhotoSource implements PhotoSource {
  final ImagePicker _picker = ImagePicker();

  @override
  Future<String?> pick({required bool camera}) async {
    final x = await _picker.pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1600,
        maxHeight: 1600);
    if (x == null) return null;
    // Re-encode so EXIF rotation is baked into the pixels (landmark coordinates
    // and the displayed image then agree) and no metadata is kept.
    final dir = await getTemporaryDirectory();
    final out = '${dir.path}/trim_face_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final f = await FlutterImageCompress.compressAndGetFile(x.path, out,
        quality: 90, minWidth: 1080, minHeight: 1080, keepExif: false);
    return f?.path ?? x.path;
  }

  @override
  Future<Uint8List?> pickAvatar({int maxBytes = 190 * 1024}) async {
    final x = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024);
    if (x == null) return null;
    var q = 85;
    var size = 640;
    Uint8List? out;
    while (q >= 40) {
      out = await FlutterImageCompress.compressWithFile(x.path,
          minWidth: size, minHeight: size, quality: q, format: CompressFormat.jpeg);
      if (out != null && out.length <= maxBytes) return out;
      q -= 15;
      size -= 100;
    }
    return out != null && out.length <= maxBytes ? out : null;
  }
}

// ----------------------------------------------------------------- gallery

class GallerySaveException implements Exception {
  final String message;
  GallerySaveException(this.message);
  @override
  String toString() => message;
}

abstract class GallerySaver {
  Future<void> savePng(Uint8List bytes, String name);
}

class GalGallerySaver implements GallerySaver {
  @override
  Future<void> savePng(Uint8List bytes, String name) async {
    try {
      if (!await Gal.hasAccess()) {
        if (!await Gal.requestAccess()) {
          throw GallerySaveException(
              'Photo access was not allowed. Enable it in Settings to save your look.');
        }
      }
      await Gal.putImageBytes(bytes, album: 'Trim', name: name);
    } on GalException catch (e) {
      throw GallerySaveException('Could not save: ${e.type.message}');
    }
  }
}

// ----------------------------------------------------------- face analysis

class FaceAnalysis {
  final int faceCount;
  final FaceLandmarks? landmarks;
  final double imageWidth, imageHeight;
  final double? brightness;
  const FaceAnalysis(
      {required this.faceCount,
      this.landmarks,
      required this.imageWidth,
      required this.imageHeight,
      this.brightness});
}

abstract class FaceAnalysisService {
  Future<FaceAnalysis> analyze(String imagePath);
  Future<FaceAnalysis> analyzeBytes(Uint8List jpegBytes, double imageWidth, double imageHeight);
  void dispose();
}

/// Uses MediaPipe Face Landmarker (478 points, bundled model) via a Kotlin
/// method channel. Fully on-device; the photo is never uploaded.
class MediaPipeFaceAnalysisService implements FaceAnalysisService {
  static const _channel = MethodChannel('com.tokenburners.trim/face_landmarker');

  @override
  Future<FaceAnalysis> analyze(String imagePath) async {
    final bytes = await File(imagePath).readAsBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final desc = await ui.ImageDescriptor.encoded(buffer);
    final w = desc.width.toDouble(), h = desc.height.toDouble();

    double? brightness;
    try {
      final codec = await desc.instantiateCodec(targetWidth: 64);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data != null) brightness = meanLuminance(data.buffer.asUint8List());
      frame.image.dispose();
    } catch (_) {}
    desc.dispose();
    buffer.dispose();

    final result = await _channel.invokeMapMethod<String, dynamic>(
        'detect', {'path': imagePath});
    if (result == null) {
      return FaceAnalysis(faceCount: 0, imageWidth: w, imageHeight: h, brightness: brightness);
    }

    final faceCount = result['faceCount'] as int;
    if (faceCount == 0 || result['landmarks'] == null) {
      return FaceAnalysis(faceCount: faceCount, imageWidth: w, imageHeight: h, brightness: brightness);
    }

    FaceLandmarks? lm;
    if (faceCount == 1) {
      final raw = (result['landmarks'] as List).cast<double>();
      final count = raw.length ~/ 3;
      final pts = List<Pt>.generate(
        count,
        (i) => Pt(raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2]),
      );
      if (pts.length >= 468) {
        lm = FaceLandmarks.fromMesh(pts);
      }
    }
    return FaceAnalysis(
        faceCount: faceCount, landmarks: lm, imageWidth: w, imageHeight: h, brightness: brightness);
  }

  @override
  Future<FaceAnalysis> analyzeBytes(Uint8List jpegBytes, double imageWidth, double imageHeight) async {
    // Brightness is skipped for frame samples (not worth the cost at ~500ms intervals).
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
    return FaceAnalysis(
        faceCount: faceCount, landmarks: lm, imageWidth: imageWidth, imageHeight: imageHeight);
  }

  @override
  void dispose() {
    _channel.invokeMethod<void>('close');
  }
}

// --------------------------------------------------------------------- url

abstract class UrlOpener {
  Future<bool> open(String url);
}

class LauncherUrlOpener implements UrlOpener {
  @override
  Future<bool> open(String url) async {
    try {
      return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
