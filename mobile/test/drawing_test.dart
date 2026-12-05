// Pen drawing: the PNG the phone saves is accepted by the web's validator, a
// WebP drawn on the web survives being drawn over, and the pens behave like
// components/journal-editor/use-drawing-canvas.ts.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pin_paper/features/drawing/drawing_raster.dart';
import 'package:pin_paper/features/drawing/drawing_session.dart';

Future<({int w, int h, ByteData px})> decode(String dataUrl) async {
  final codec = await ui.instantiateImageCodec(drawingBytes(dataUrl));
  final image = (await codec.getNextFrame()).image;
  final px = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return (w: image.width, h: image.height, px: px);
}

int alphaAt(ByteData px, int w, double fx, double fy, int h) {
  final x = (fx * w).round().clamp(0, w - 1), y = (fy * h).round().clamp(0, h - 1);
  return px.getUint8((y * w + x) * 4 + 3);
}

const red = Color(0xFFD33F49);

Stroke line(PenType pen, {double y = .3, Color color = red}) => Stroke(
      pen: pen,
      color: color,
      points: [for (var i = 0; i <= 20; i++) Offset(.1 + i * .04, y)],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('a stroke becomes a PNG data URL the web accepts', () async {
    final data = await compositeDrawing(null, [line(PenType.brush)]);
    expect(data, isNotNull);
    expect(isValidInlineDrawing(data!), isTrue);
    final img = await decode(data);
    expect(img.w, 840);
    expect(img.h, 1200);
    expect(alphaAt(img.px, img.w, .5, .3, img.h), 255);
    expect(alphaAt(img.px, img.w, .5, .6, img.h), 0, reason: 'untouched area stays transparent');
    Directory('test/fixtures').createSync(recursive: true);
    File('test/fixtures/dart_drawing.txt').writeAsStringSync('$data\n');
    final node = Platform.environment['NODE_BINARY'] ?? 'node';
    try {
      final result = await Process.run(node, ['--experimental-strip-types', 'tool/verify_drawing_fixture.mjs']);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    } on ProcessException {
      markTestSkipped('Node is not installed; run tool/verify_drawing_fixture.mjs manually.');
    }
  });

  test('drawing over a drawing made on the web keeps the old strokes', () async {
    final web = File('test/fixtures/web_drawing.txt').readAsStringSync().trim();
    expect(web, startsWith('data:image/webp;base64,'));
    final data = await compositeDrawing(web, [line(PenType.fine, y: .7)]);
    final img = await decode(data!);
    // The web stroke was at 15% of the height (60 of 400 px), across the page.
    expect(alphaAt(img.px, img.w, .5, .15, img.h), greaterThan(200));
    expect(alphaAt(img.px, img.w, .5, .7, img.h), 255);
  });

  test('pens use the web opacity and the eraser clears pixels', () async {
    final pencil = await compositeDrawing(null, [line(PenType.pencil)]);
    final pencilPx = await decode(pencil!);
    final a = alphaAt(pencilPx.px, pencilPx.w, .5, .3, pencilPx.h);
    expect(a, inInclusiveRange(150, 165), reason: '0.62 opacity');

    final marker = await compositeDrawing(null, [line(PenType.highlighter)]);
    final markerPx = await decode(marker!);
    expect(alphaAt(markerPx.px, markerPx.w, .5, .3, markerPx.h), inInclusiveRange(25, 36), reason: '0.12 opacity');

    final base = await compositeDrawing(null, [line(PenType.brush)]);
    final erased = await compositeDrawing(base, [line(PenType.eraser)]);
    expect(erased, isNull, reason: 'erasing everything removes the drawing');
  });

  test('the highlighter stays on its starting line like on the web', () async {
    final slanted = Stroke(
      pen: PenType.highlighter,
      color: red,
      points: [for (var i = 0; i <= 20; i++) Offset(.1 + i * .04, .3 + i * .01)],
    );
    final data = await compositeDrawing(null, [slanted]);
    final img = await decode(data!);
    expect(alphaAt(img.px, img.w, .8, .3, img.h), greaterThan(0));
    expect(alphaAt(img.px, img.w, .8, .45, img.h), 0);
  });

  test('a busy drawing is shrunk until it fits in 512 KB', () async {
    final strokes = <Stroke>[
      for (var s = 0; s < 400; s++)
        Stroke(
          pen: PenType.brush,
          color: Color(0xFF000000 | ((s * 7919) & 0xFFFFFF)),
          points: [for (var i = 0; i < 40; i++) Offset(((s * 37 + i * 13) % 100) / 100, ((s * 53 + i * 29 + s) % 100) / 100)],
        ),
    ];
    final data = await compositeDrawing(null, strokes);
    expect(isValidInlineDrawing(data!), isTrue);
  });

  test('session merges strokes, undoes and erases all', () async {
    String? stored;
    final session = DrawingSession(read: () => stored, write: (d) => stored = d, onError: (e) => throw e);
    await (() async {
      session.begin(const Offset(.2, .2));
      session.extend(const Offset(.6, .2));
      session.end();
      while (session.pending.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    })();
    expect(stored, isNotNull);
    expect(session.canUndo, isTrue);
    session.undo();
    expect(stored, isNull);
    await (() async {
      session.begin(const Offset(.2, .2));
      session.end();
      while (session.pending.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    })();
    expect(stored, isNotNull);
    session.eraseAll();
    expect(stored, isNull);
    session.undo();
    expect(stored, isNotNull);
  });
}

