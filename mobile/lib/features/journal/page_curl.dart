/// Geometry and shading of a paper page being turned by hand: the same rules as
/// the web editor (lib/page-curl.ts). Pure maths plus one painter.
///
/// Page space: x runs from the spine (0) to the free edge (w), y runs down.
/// `grip` is the point of the free edge being held, `point` is where it is now.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

const pageCornerRadius = 10.0;

class Fold {
  const Fold({required this.normal, required this.middle, required this.depth, required this.lifted, required this.flat, required this.flap});

  /// Unit vector across the crease, pointing at the lifted part.
  final Offset normal;

  /// A point on the crease.
  final Offset middle;

  /// How far the lifted part reaches from the crease.
  final double depth;

  /// The part of the sheet that has left its place, the part that still lies
  /// flat, and where the lifted part lies now, showing the back of the sheet.
  final List<Offset> lifted, flat, flap;

  Offset mirror(Offset p) => p - normal * (2 * _across(p, middle, normal));
}

double _across(Offset p, Offset middle, Offset normal) => (p.dx - middle.dx) * normal.dx + (p.dy - middle.dy) * normal.dy;

/// Paper does not stretch: the held point stays as close to both ends of the
/// spine as it was.
Offset holdOnPaper(Offset point, Offset grip, double h) {
  var held = point;
  for (var step = 0; step < 24; step++) {
    var moved = 0.0;
    for (final y in [0.0, h]) {
      final end = Offset(0, y), reach = (grip - end).distance, now = (held - end).distance;
      if (now <= reach) continue;
      moved = math.max(moved, now - reach);
      held = end + (held - end) * (reach / now);
    }
    if (moved < .05) break;
  }
  return held;
}

/// The part of a convex polygon on one side of the crease.
List<Offset> _cut(List<Offset> polygon, Offset middle, Offset normal, double sign) {
  final out = <Offset>[];
  for (var i = 0; i < polygon.length; i++) {
    final a = polygon[i], b = polygon[(i + 1) % polygon.length];
    final sa = _across(a, middle, normal) * sign, sb = _across(b, middle, normal) * sign;
    if (sa >= 0) out.add(a);
    if (sa * sb < 0) out.add(Offset.lerp(a, b, sa / (sa - sb))!);
  }
  return out;
}

/// Outline of the sheet; the two outer corners are round.
List<Offset> _sheet(double w, double h, double radius) => [
      Offset.zero,
      for (final (y, start) in [(radius, -math.pi / 2), (h - radius, 0.0)])
        for (var step = 0; step <= 6; step++)
          Offset(w - radius, y) + Offset.fromDirection(start + step * math.pi / 12, radius),
      Offset(0, h),
    ];

/// The fold that brings [grip] to [point], or null while the page lies flat.
Fold? foldPage(Offset point, Offset grip, double w, double h, {double radius = pageCornerRadius}) {
  final pull = grip - point, pulled = pull.distance;
  if (pulled < .5) return null;
  final normal = pull / pulled, middle = (grip + point) / 2;
  final outline = _sheet(w, h, radius), lifted = _cut(outline, middle, normal, 1);
  return Fold(
    normal: normal,
    middle: middle,
    depth: pulled / 2,
    lifted: lifted,
    flat: _cut(outline, middle, normal, -1),
    flap: [for (final p in lifted) p - normal * (2 * _across(p, middle, normal))],
  );
}

/// Where the held edge is after [share] (0…1) of a turn.
///
/// Up to the middle of the page the edge stays under the finger; past it the
/// page goes the rest of the way over, faster than the finger. [lift] is how far
/// the finger has moved up or down; it fades out at both ends of the turn.
Offset turnPoint(double share, {required double grip, required double lift, required double w, required double h}) {
  final t = share.clamp(0.0, 1.0);
  final x = t < .5 ? w * (1 - t) : w / 2 - (t - .5) * 3 * w;
  return holdOnPaper(Offset(x, grip * h + lift * math.min(1, math.sin(math.pi * t) * 1.6)), Offset(w, grip * h), h);
}

/// Where a finger at [y] (0…1 from the top) holds the edge: near a corner it takes the corner.
double gripAt(double y) => y > .66 ? 1 : (y < .2 ? 0 : y);

Path polygonPath(List<Offset> polygon) => Path()..addPolygon(polygon, true);

const _shadow = Color(0xFF261810), _light = Color(0xFFFFFCF4);

/// The blank back of the turning page with its light and shadow, and the shade it
/// throws on the page below.
class CurlPainter extends CustomPainter {
  const CurlPainter({required this.fold, required this.paper, this.fade = 1});

  final Fold fold;

  /// Colour of the turning sheet; its back is blank.
  final Color paper;

  /// The page leaves the screen on the left; it fades instead of vanishing.
  final double fade;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, reach = math.min(fold.depth * 1.05, w * .26);
    // The shadow fades while the page comes to rest on the other side.
    final strength = ((w - fold.depth) / (w * .35)).clamp(.12, 1.0) * fade;
    Paint across(double length, List<(double, Color, double)> stops) => Paint()
      ..shader = ui.Gradient.linear(
        fold.middle,
        fold.middle + fold.normal * length,
        [for (final (_, color, alpha) in stops) color.withValues(alpha: alpha * strength)],
        [for (final (offset, _, _) in stops) offset],
      );

    // The page turns on the spine: what has gone past it is under the cover, not
    // hanging in the air beside the book. The sheet is hinged at the left edge.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, -size.height, size.width + 80, size.height * 2));
    canvas.drawPath(
      polygonPath(fold.lifted),
      across(reach * 1.35, const [(0, _shadow, .5), (.25, _shadow, .24), (.6, _shadow, .08), (1, _shadow, 0)]),
    );
    final flap = polygonPath(fold.flap);
    canvas.drawPath(
      flap,
      Paint()
        ..color = _shadow.withValues(alpha: .34 * strength)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.min(13, 3 + fold.depth * .06)),
    );
    canvas.drawPath(flap, Paint()..color = paper.withValues(alpha: fade));
    // The roll: dark at the bend, a band of light where the paper faces the lamp, then flat.
    canvas.drawPath(
      flap,
      across(-reach, const [
        (0, _shadow, .42),
        (.07, _shadow, .2),
        (.22, _shadow, .03),
        (.38, _light, .32),
        (.52, _light, .13),
        (.72, _shadow, .07),
        (1, _shadow, .035),
      ]),
    );
    canvas.drawPath(
      flap,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = _light.withValues(alpha: .55 * strength),
    );
    // Dip toward the spine where the turning page slips under the cover.
    final gutter = math.min(26.0, w * .08);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, gutter, size.height),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(gutter, 0), [
          _shadow.withValues(alpha: .38 * fade),
          _shadow.withValues(alpha: 0),
        ]),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CurlPainter old) => old.fold != fold || old.paper != paper || old.fade != fade;
}
