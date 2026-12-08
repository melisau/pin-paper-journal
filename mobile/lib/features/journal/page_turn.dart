import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Book-style page turn for the journal pager, matching the web editor.
///
/// A page that has moved left of the viewport (delta < 0) hinges on its left
/// edge like a leaf: going forward the current leaf swings away to the left,
/// going back the previous leaf swings in from the left. The page on the other
/// side stays put underneath and fades in or out. With reduced motion the
/// plain slide of [PageView] is kept.
class PageTurn extends StatelessWidget {
  const PageTurn({
    super.key,
    required this.pager,
    required this.index,
    required this.current,
    required this.child,
  });

  final PageController pager;
  final int index;

  /// Page the pager is settled on, used before the pager has a position.
  final int current;
  final Widget child;

  @visibleForTesting
  static double deltaOf(PageController pager, int index, int current) {
    final page = pager.hasClients && pager.position.haveDimensions ? (pager.page ?? current.toDouble()) : current.toDouble();
    return index - page;
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: pager,
        child: child,
        builder: (context, child) {
          final delta = deltaOf(pager, index, current);
          final near = delta.abs() < 1;
          // Cancel the slide so the pages stack like the leaves of a book.
          // Pages a full slot away keep their natural, off-screen position.
          final shift = Offset(near ? -delta * constraints.maxWidth : 0, 0);
          final angle = delta < 0 ? math.max(delta, -1) * math.pi / 2 * 0.96 : 0.0;
          final opacity = !near ? 0.0 : (delta >= 0 ? 1 - delta : 1 + delta * 0.6);
          final matrix = Matrix4.identity()
            ..setEntry(3, 2, 0.0011)
            ..rotateY(angle);
          return IgnorePointer(
            ignoring: !near,
            child: Transform.translate(
              offset: shift,
              child: Transform(
                alignment: Alignment.centerLeft,
                transform: matrix,
                child: Opacity(opacity: opacity.clamp(0.0, 1.0), child: child),
              ),
            ),
          );
        },
      ),
    );
  }
}
