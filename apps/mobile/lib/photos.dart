import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

const maxPhotos = 3;
const _limit = 500000;

/// Opens the camera, or the phone's own photo chooser. Neither gives the app access to other photos.
/// Android makes the photo smaller first, which also turns newer formats into JPEG.
Future<List<XFile>> pickPhotos({required bool camera, required int room}) async {
  final picker = ImagePicker();
  if (camera || room == 1) {
    final one = await picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 1280, maxHeight: 1280, imageQuality: 85,
    );
    return [?one];
  }
  return picker.pickMultiImage(maxWidth: 1280, maxHeight: 1280, imageQuality: 85, limit: room);
}

/// Draws a photo again as a small JPEG. That also drops the hidden location a phone saves in it.
Future<Uint8List> shrink(Uint8List photo) => compute(_shrink, photo);

Uint8List _shrink(Uint8List photo) {
  final read = img.decodeImage(photo);
  if (read == null) throw const FormatException('not a photo');
  final upright = img.bakeOrientation(read);
  for (final (side, quality) in const [(1280, 80), (1280, 60), (900, 60), (640, 50)]) {
    final longest = upright.width > upright.height ? upright.width : upright.height;
    final scale = longest > side ? side / longest : 1.0;
    final width = (upright.width * scale).round().clamp(1, side);
    final height = (upright.height * scale).round().clamp(1, side);
    // A fresh white picture holds nothing from the original file but what is drawn on it.
    final page = img.Image(width: width, height: height)..clear(img.ColorRgb8(255, 255, 255));
    img.compositeImage(page, img.copyResize(upright, width: width, height: height, interpolation: img.Interpolation.average));
    final small = img.encodeJpg(page, quality: quality);
    if (small.length <= _limit) return small;
  }
  throw const FormatException('photo too big');
}
