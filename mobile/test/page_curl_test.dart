// The page curl follows the same rules as the web (tests/page-curl.test.ts).
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pin_paper/features/journal/page_curl.dart';

const w = 400.0, h = 571.0;

double area(List<Offset> polygon) {
  var sum = 0.0;
  for (var i = 0; i < polygon.length; i++) {
    final a = polygon[i], b = polygon[(i + 1) % polygon.length];
    sum += a.dx * b.dy - b.dx * a.dy;
  }
  return sum.abs() / 2;
}

void main() {
  test('never tears the page from the spine or loses a part of it', () {
    final sheet = w * h - 2 * (1 - math.pi / 4) * pageCornerRadius * pageCornerRadius;
    for (final at in [0.0, .4, 1.0]) {
      final grip = Offset(w, at * h);
      for (final x in [-1.4, -1.0, -.6, -.1, .3, .8, 1.3]) {
        for (final y in [-.5, .1, .6, 1.0, 1.5]) {
          final held = holdOnPaper(Offset(x * w, y * h), grip, h), fold = foldPage(held, grip, w, h);
          if (fold == null) continue;
          for (final end in [Offset.zero, const Offset(0, h)]) {
            final across = (end - fold.middle).dx * fold.normal.dx + (end - fold.middle).dy * fold.normal.dy;
            expect(across, lessThan(.1), reason: 'the spine stays down for $at $x $y');
          }
          expect(area(fold.lifted) + area(fold.flat), closeTo(sheet, 5));
          expect(area(fold.flap), closeTo(area(fold.lifted), .01));
          expect((fold.mirror(grip) - held).distance, lessThan(.01));
        }
      }
    }
  });

  test('a page at rest has no fold', () {
    expect(foldPage(const Offset(w, h), const Offset(w, h), w, h), isNull);
  });

  test('a turn starts at the free edge, stays under the finger and ends on the other side', () {
    Offset at(double share, {double lift = 0}) => turnPoint(share, grip: 1, lift: lift, w: w, h: h);
    expect(at(0), const Offset(w, h));
    expect(at(.25).dx, closeTo(w * .75, .01));
    expect(at(1).dx, closeTo(-w, .01));
    expect(at(1, lift: -80).dy, closeTo(h, .5), reason: 'the page lands flat, wherever the finger is');
    expect(at(.4, lift: -80).dy, lessThan(h - 50));
    var last = w + 1;
    for (var i = 0; i <= 20; i++) {
      final x = at(i / 20, lift: -60).dx;
      expect(x, lessThan(last));
      last = x;
    }
  });

  test('near a corner the finger takes the corner', () {
    expect(gripAt(.05), 0);
    expect(gripAt(.4), .4);
    expect(gripAt(.9), 1);
  });
}
