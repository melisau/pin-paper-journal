/// Pen strokes and the raster the web editor also stores in `drawingData`
/// (lib/drawing-storage.ts, components/journal-editor/use-drawing-canvas.ts).
///
/// The page keeps one transparent image as a `data:image/…;base64,` URL, at
/// most 512 KB. Strokes are recorded as fractions of the page box, so they
/// land in the same place whatever the screen size. Pen widths, opacity and
/// blend modes copy `configurePen` on the web.
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

enum PenType { fine, pencil, highlighter, brush, eraser }

/// Same colours as `penPalette` on the web.
const penPalette = [
  Color(0xFF5B4B43), Color(0xFFA96F69), Color(0xFFD79B9B), Color(0xFFD9BD72),
  Color(0xFF91A58F), Color(0xFF86A7B2), Color(0xFF9485A7), Color(0xFFB5917F),
];

const maxDrawingBytes = 512 * 1024;

/// Web pages are laid out at 560 px; widths below are in those units.
const _designWidth = 560.0;
const _startPixelWidth = 840.0;
const _maxDimension = 1600.0;
const pageAspect = 10 / 7;

class Stroke {
  const Stroke({required this.pen, required this.color, required this.points, this.fontSize = 18});

  final PenType pen;
  final Color color;

  /// Fractions of page width (x) and page height (y), 0…1.
  final List<Offset> points;

  /// Page font size; the highlighter is as thick as the text line.
  final double fontSize;

  Stroke withPoint(Offset p) => Stroke(pen: pen, color: color, points: [...points, p], fontSize: fontSize);

  /// Width in web design pixels.
  double get designWidth => switch (pen) {
        PenType.fine => 2,
        PenType.pencil => 3,
        PenType.highlighter => (fontSize * .65).clamp(8, 13).toDouble(),
        PenType.eraser => 22,
        PenType.brush => 7,
      };

  double get opacity => switch (pen) { PenType.highlighter => .12, PenType.pencil => .62, _ => 1 };
}

/// Paints [stroke] on [canvas] for a page box of [size] pixels. A highlighter
/// stays on the line where it started, as on the web.
void paintStroke(ui.Canvas canvas, Stroke stroke, Size size, {bool preview = false}) {
  if (stroke.points.isEmpty) return;
  final unit = size.width / _designWidth;
  final width = stroke.designWidth * unit;
  final lockedY = stroke.pen == PenType.highlighter ? stroke.points.first.dy : null;
  final pts = [for (final p in stroke.points) Offset(p.dx * size.width, (lockedY ?? p.dy) * size.height)];
  final erasing = stroke.pen == PenType.eraser;
  final color = erasing ? const Color(0xFF000000) : stroke.color;
  final blend = erasing && !preview
      ? BlendMode.clear
      : stroke.pen == PenType.highlighter
          ? BlendMode.multiply
          : BlendMode.srcOver;
  final base = Paint()
    ..color = erasing && preview ? const Color(0x33888888) : color.withValues(alpha: stroke.opacity)
    ..blendMode = blend
    ..isAntiAlias = true;
  final round = stroke.pen != PenType.highlighter;
  final line = Paint.from(base)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = round ? StrokeCap.round : StrokeCap.butt
    ..strokeJoin = StrokeJoin.round;
  if (pts.length == 1) {
    canvas.drawCircle(pts.first, width / 2 < 1 ? 1 : width / 2, base..style = PaintingStyle.fill);
    return;
  }
  final path = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (var i = 1; i < pts.length - 1; i++) {
    final mid = Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2);
    path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
  }
  path.lineTo(pts.last.dx, pts.last.dy);
  canvas.drawPath(path, line);
}

/// Adds [strokes] to the page drawing [existing] (a data URL or null) and
/// returns the new data URL. Output is PNG, which the web reads and
/// validates like its own WebP (`validateInlineDrawing`). Shrinks the image
/// until it fits in 512 KB, like `serializeDrawing`. Returns null when the
/// drawing ends up empty (everything erased).
Future<String?> compositeDrawing(String? existing, List<Stroke> strokes) async {
  ui.Image? base;
  if (existing != null && existing.startsWith('data:image/')) {
    try {
      final codec = await ui.instantiateImageCodec(base64.decode(existing.substring(existing.indexOf(',') + 1)));
      base = (await codec.getNextFrame()).image;
    } catch (_) {
      base = null; // Unreadable old drawing: start over rather than fail to save.
    }
  }
  var pixelWidth = _startPixelWidth;
  for (var attempt = 0; attempt < 6; attempt++) {
    final size = Size(pixelWidth.roundToDouble(), (pixelWidth * pageAspect).roundToDouble());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, Offset.zero & size);
    if (base != null) {
      canvas.drawImageRect(
        base,
        Rect.fromLTWH(0, 0, base.width.toDouble(), base.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    for (final stroke in strokes) {
      paintStroke(canvas, stroke, size);
    }
    final image = await recorder.endRecording().toImage(size.width.toInt(), size.height.toInt());
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    final empty = await _isBlank(image);
    image.dispose();
    if (empty) {
      base?.dispose();
      return null;
    }
    if (bytes.length <= maxDrawingBytes) {
      base?.dispose();
      return 'data:image/png;base64,${base64.encode(bytes)}';
    }
    pixelWidth = (pixelWidth * .75).floorToDouble().clamp(128, _maxDimension);
  }
  base?.dispose();
  throw const DrawingTooLarge();
}

Future<bool> _isBlank(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final bytes = data.buffer.asUint8List();
  for (var i = 3; i < bytes.length; i += 4) {
    if (bytes[i] != 0) return false;
  }
  return true;
}

class DrawingTooLarge implements Exception {
  const DrawingTooLarge();
}

/// Same check as `validateInlineDrawing` on the web.
bool isValidInlineDrawing(String source) {
  if (!RegExp(r'^data:image/(?:png|webp);base64,[A-Za-z0-9+/]*={0,2}$').hasMatch(source)) return false;
  final encoded = source.substring(source.indexOf(',') + 1);
  final bytes = (encoded.length * 3 / 4).floor() - (encoded.endsWith('==') ? 2 : encoded.endsWith('=') ? 1 : 0);
  return bytes <= maxDrawingBytes;
}

Uint8List drawingBytes(String dataUrl) => base64.decode(dataUrl.substring(dataUrl.indexOf(',') + 1));
