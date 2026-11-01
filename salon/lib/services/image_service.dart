import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../core/config.dart';

class PickedImage {
  PickedImage(this.bytes, this.mime);
  final Uint8List bytes;
  final String mime;
}

/// Pick from gallery/camera and compress to <= 200 KB (server cap) as JPEG.
class ImageService {
  static Future<PickedImage?> pick({bool camera = false, int maxSide = 1024}) async {
    final x = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: maxSide.toDouble(), maxHeight: maxSide.toDouble());
    if (x == null) return null;
    return compress(x.path, maxSide: maxSide);
  }

  static Future<PickedImage?> compress(String path, {int maxSide = 1024}) async {
    var quality = 85;
    var side = maxSide;
    for (var i = 0; i < 8; i++) {
      final out = await FlutterImageCompress.compressWithFile(path,
          minWidth: side, minHeight: side, quality: quality, format: CompressFormat.jpeg);
      if (out == null) return null;
      if (out.length <= AppConfig.maxImageBytes) return PickedImage(out, 'image/jpeg');
      quality = quality > 50 ? quality - 12 : quality;
      side = (side * 0.8).round();
    }
    return null; // could not get under the cap
  }
}
