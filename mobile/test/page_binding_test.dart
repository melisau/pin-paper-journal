import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/features/journal/page_binding.dart';

void main() {
  testWidgets('cover edge and the pages below show around a whole sheet', (tester) async {
    const key = ValueKey('book');
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: Padding(
              padding: EdgeInsets.all(30),
              child: SizedBox(width: 200, height: 280, child: PageBinding(cover: Color(0xFF1F4D36))),
            ),
          ),
        ),
      ),
    );
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final pixels = (await tester.runAsync(() async {
      final image = await boundary.toImage();
      return image.toByteData(format: ui.ImageByteFormat.rawRgba);
    }))!;
    Color at(int x, int y) {
      final i = (y * 260 + x) * 4;
      return Color.fromARGB(pixels.getUint8(i + 3), pixels.getUint8(i), pixels.getUint8(i + 1), pixels.getUint8(i + 2));
    }

    const sheet = Color(0xFFEFE6D3), edge = Color(0xFFCFC2A9);
    bool cover(Color c) => c.a == 1 && c.g > c.r && c.g > c.b;

    expect(at(130, 170), sheet, reason: 'one whole sheet under the page');
    expect(at(40, 170), sheet, reason: 'also where the clipped layers begin');
    expect(at(233, 170), edge, reason: 'the pages below stick out on the right');
    expect(cover(at(27, 170)), isTrue, reason: 'cover on the left');
    expect(cover(at(235, 170)), isTrue, reason: 'cover on the right');
    expect(cover(at(130, 26)), isTrue, reason: 'cover above');
  });
}
