/// Photo limits and compression (web: lib/image-compression.ts).
library;

import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'errors.dart';

const maxImageBytes = 10 * 1024 * 1024;
const maxCompressedImageBytes = 2 * 1024 * 1024;
const maxImageDimension = 1600;
const imageQuality = 78;

class CompressedImage {
  CompressedImage(this.bytes, this.mimeType);
  final Uint8List bytes;
  final String mimeType;
}

/// Same rule as the web: shrink to fit [maxDimension] without upscaling.
({int width, int height}) containSize(int width, int height, int maxDimension) {
  if (width <= 0 || height <= 0 || maxDimension <= 0) throw ArgumentError('Invalid image dimensions');
  final longest = width > height ? width : height;
  final scale = longest > maxDimension ? maxDimension / longest : 1.0;
  return (width: (width * scale).round(), height: (height * scale).round());
}

void checkSourceSize(int bytes) {
  if (bytes > maxImageBytes) throw JournalException('Images must be 10 MB or smaller.');
}

void checkCompressedSize(int bytes) {
  if (bytes > maxCompressedImageBytes) {
    throw JournalStorageLimitException('This photo is still larger than 2 MB after compression. Choose a smaller image.');
  }
}

/// WebP at quality 78, at most 1600 px on the long side. Falls back to JPEG
/// on platforms that cannot encode WebP (iOS).
Future<CompressedImage> compressPhoto(String path, int sourceBytes) async {
  checkSourceSize(sourceBytes);
  Uint8List? out;
  var mime = 'image/webp';
  try {
    out = await FlutterImageCompress.compressWithFile(path,
        minWidth: maxImageDimension, minHeight: maxImageDimension, quality: imageQuality, format: CompressFormat.webp);
  } catch (_) {
    out = null;
  }
  if (out == null || out.isEmpty) {
    mime = 'image/jpeg';
    out = await FlutterImageCompress.compressWithFile(path,
        minWidth: maxImageDimension, minHeight: maxImageDimension, quality: imageQuality, format: CompressFormat.jpeg);
  }
  if (out == null || out.isEmpty) {
    throw JournalException('This image format could not be opened. Try a JPG, PNG, or WebP image.');
  }
  checkCompressedSize(out.length);
  return CompressedImage(out, mime);
}
