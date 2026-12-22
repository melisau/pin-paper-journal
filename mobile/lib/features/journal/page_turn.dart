import 'package:material_ui/material_ui.dart';

import 'page_curl.dart';

/// Where the turning page is held. Written by the finger on the pager, read by
/// the pages while they are drawn.
class TurnGrip {
  /// 0 is the top corner, 1 the bottom corner.
  double at = 1;

  /// How far the held edge is above (negative) or below where it lay.
  double lift = 0;

  bool _touched = false;

  void press(double y, double height) {
    _touched = true;
    at = gripAt(height <= 0 ? 1 : y / height);
    lift = 0;
  }

  void drag(double dy) => lift += dy;

  /// A turn the app makes by itself lifts the bottom corner.
  void byItself(double height) {
    _touched = false;
    at = 1;
    lift = -height * .16;
  }

  /// A slow drag that never moves up or down still lifts a corner a little.
  double liftFor(double height) => _touched && lift.abs() < 1 ? (at > .5 ? -1 : 1) * height * .03 : lift;
}

/// Turns the pages of the journal pager like paper: the page curls up at its
/// free edge and rolls over to the left, over the page below it. The pager keeps
/// its position, physics and semantics; only the drawing changes. With reduced
/// motion the plain slide of [PageView] is kept.
///
/// The pager paints later pages on top. So the page *below* is the one that is
/// clipped to what has been uncovered, and it also draws the curl.
class PageTurn extends StatelessWidget {
  const PageTurn({
    super.key,
    required this.pager,
    required this.index,
    required this.current,
    required this.grip,
    required this.turningPaper,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.aspectRatio,
  });

  final PageController pager;
  final int index;

  /// Page the pager is settled on, used before the pager has a position.
  final int current;
  final TurnGrip grip;

  /// Colour of the page before this one, whose back shows while it turns.
  final Color turningPaper;

  /// Room around the page, and its shape.
  final EdgeInsets padding;
  final double? aspectRatio;
  final Widget child;

  @visibleForTesting
  static double deltaOf(PageController pager, int index, int current) {
    final page = pager.hasClients && pager.position.haveDimensions ? (pager.page ?? current.toDouble()) : current.toDouble();
    return index - page;
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, area) => AnimatedBuilder(
        animation: pager,
        child: child,
        builder: (context, child) {
          final delta = still ? 0.0 : deltaOf(pager, index, current), near = delta.abs() < 1;
          Widget sheet = LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth, h = box.maxHeight;
            Fold? fold;
            var fade = 1.0;
            // The page coming into view: how far the page above it has turned.
            if (delta > 0 && near) {
              final point = turnPoint(1 - delta, grip: grip.at, lift: grip.liftFor(h), w: w, h: h);
              fold = foldPage(point, Offset(w, grip.at * h), w, h);
              fade = ((point.dx + w) / (w * .3)).clamp(0.0, 1.0);
            }
            final hidden = delta > 0 && near && fold == null;
            return CustomPaint(
              foregroundPainter: fold == null ? null : CurlPainter(fold: fold, paper: turningPaper, fade: fade),
              child: ClipPath(
                clipBehavior: fold == null && !hidden ? Clip.none : Clip.antiAlias,
                clipper: _Uncovered(hidden ? const [] : fold?.lifted),
                child: child,
              ),
            );
          });
          if (aspectRatio != null) sheet = AspectRatio(aspectRatio: aspectRatio!, child: sheet);
          return IgnorePointer(
            ignoring: !near,
            child: Transform.translate(
              // Cancel the slide so the pages lie on each other like the leaves of a book.
              // Pages a full slot away keep their natural, off-screen position.
              offset: Offset(near ? -delta * area.maxWidth : 0, 0),
              child: Center(child: Padding(padding: padding, child: sheet)),
            ),
          );
        },
      ),
    );
  }
}

class _Uncovered extends CustomClipper<Path> {
  const _Uncovered(this.polygon);

  /// Null when the whole page shows.
  final List<Offset>? polygon;

  @override
  Path getClip(Size size) => polygon == null ? (Path()..addRect(Offset.zero & size)) : polygonPath(polygon!);

  @override
  bool shouldReclip(_Uncovered old) => old.polygon != polygon;
}
