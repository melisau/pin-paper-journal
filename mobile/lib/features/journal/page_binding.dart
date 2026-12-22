/// The open book around the page: cloth cover, stacked page edges and ribbon.
/// Looks like the web editor (app/styles/components/book.css).
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../data/journal_page.dart';
import 'page_curl.dart';

/// The journal lies on a dark green desk in both themes, so the paper stands out.
abstract final class DeskColors {
  static const text = Color(0xFFF3EEE2);
  static const muted = Color(0xFFD3DCCF);

  static BoxDecoration of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      gradient: RadialGradient(
        center: const Alignment(-.3, -.6),
        radius: 1.1,
        colors: dark
            ? const [Color(0xFF243D36), Color(0xFF182C27), Color(0xFF0F1E1A)]
            : const [Color(0xFF36524A), Color(0xFF1F3A33), Color(0xFF142822)],
        stops: const [0, .5, 1],
      ),
    );
  }
}

const _coverColors = {
  'journal-1': Color(0xFF5B2A1C),
  'journal-2': Color(0xFF5B2A1F),
  'journal-3': Color(0xFF24344F),
  'journal-4': Color(0xFFC98F82),
  'journal-5': Color(0xFFD3A544),
  'journal-6': Color(0xFFDCC988),
  'journal-7': Color(0xFF55202A),
  'journal-8': Color(0xFF201F1F),
  'journal-9': Color(0xFF43291F),
  'journal-10': Color(0xFFCBA9BC),
  'journal-11': Color(0xFFA3B7DA),
  'journal-12': Color(0xFFADBFA9),
  'journal-13': Color(0xFF1F4D36),
};
const _toneColors = {'rose': Color(0xFF8F5560), 'sage': Color(0xFF6F7F66), 'blue': Color(0xFF5D7590)};

/// Colour of the cover's edge around the open page (web: lib/cover-colors.ts).
Color coverEdgeColor(Book book) => _coverColors[book.cover] ?? _toneColors[book.tone] ?? const Color(0xFF5A2430);

/// Room the binding needs around the page.
const bindingRoom = EdgeInsets.fromLTRB(10, 8, 12, 24);

class PageBinding extends StatelessWidget {
  const PageBinding({super.key, required this.cover});

  final Color cover;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        // Never changes while a page turns or an item moves.
        child: RepaintBoundary(
          child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
            // Shadow and cloth are only drawn where the page does not hide them.
            Positioned.fill(
              child: ClipPath(
                clipper: const _AroundPage(),
                clipBehavior: Clip.hardEdge,
                child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
                  // The shadow has equal corners, which phones can blur cheaply.
                  const Positioned(
                    left: 0,
                    top: 8,
                    right: 0,
                    bottom: -6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.all(Radius.circular(10)),
                        boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 22, offset: Offset(0, 10))],
                      ),
                    ),
                  ),
                  Positioned(
                    left: -4,
                    top: -6,
                    right: -7,
                    bottom: -8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: cover,
                        image: const DecorationImage(
                          image: AssetImage('assets/paper/cloth.webp'),
                          repeat: ImageRepeat.repeat,
                          scale: 2,
                          filterQuality: FilterQuality.low,
                        ),
                        borderRadius: const BorderRadius.horizontal(left: Radius.circular(4), right: Radius.circular(13)),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            const Positioned.fill(child: CustomPaint(painter: _BindingPainter())),
          ]),
        ),
      );
}

/// Everything around the page, and a little below its edge.
class _AroundPage extends CustomClipper<Path> {
  const _AroundPage();

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect((Offset.zero & size).inflate(60))
    ..addRect((Offset.zero & size).deflate(pageCornerRadius + 2));

  @override
  bool shouldReclip(_AroundPage old) => false;
}

/// The edges of the pages below, on the right and at the bottom, and the ribbon.
class _BindingPainter extends CustomPainter {
  const _BindingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const radius = Radius.circular(pageCornerRadius);
    // Four edges, of which only the uppermost sheet is drawn whole.
    final below = (Offset.zero & size).deflate(pageCornerRadius + 2);
    for (var i = 3; i >= 0; i--) {
      if (i == 3) {
        canvas
          ..save()
          ..clipRect(below, clipOp: ui.ClipOp.difference, doAntiAlias: false);
      } else if (i == 0) {
        canvas.restore();
      }
      final rect = Rect.fromLTRB(0, 2, size.width + 1 + i, size.height + 1.2 * (i + 1));
      canvas.drawRRect(
        RRect.fromRectAndCorners(rect, topRight: radius, bottomRight: radius),
        Paint()..color = i.isEven ? const Color(0xFFEFE6D3) : const Color(0xFFCFC2A9),
      );
    }
    final top = size.height + 4;
    final ribbon = Path()
      ..moveTo(18, top)
      ..cubicTo(18, top + 12, 24, top + 20, 32, top + 30)
      ..lineTo(33, top + 21)
      ..lineTo(41, top + 24)
      ..cubicTo(32, top + 16, 28, top + 8, 28, top)
      ..close();
    canvas.drawPath(ribbon.shift(const Offset(1, 2)), Paint()..color = const Color(0x40000000));
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = ui.Gradient.linear(Offset(16, top), Offset(40, top), const [Color(0xFF8E2A33), Color(0xFFC2434C), Color(0xFF96303A)], const [0, .5, 1]),
    );
  }

  @override
  bool shouldRepaint(_BindingPainter old) => false;
}

/// Grain, the dip toward the spine and lamp light, drawn on the paper itself.
class PaperSurface extends StatelessWidget {
  const PaperSurface({super.key});

  @override
  Widget build(BuildContext context) => const IgnorePointer(
        child: RepaintBoundary(
          child: Stack(fit: StackFit.expand, children: [
          DecoratedBox(
            decoration: BoxDecoration(
              image: DecorationImage(image: AssetImage('assets/paper/grain.webp'), repeat: ImageRepeat.repeat, filterQuality: FilterQuality.low),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1, -.8),
                end: Alignment(1, .8),
                colors: [Color(0x3DFFF4DC), Color(0x00FFF4DC), Color(0x142B190F)],
                stops: [0, .45, 1],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0x612B190F),
                  Color(0x3D2B190F),
                  Color(0x212B190F),
                  Color(0x102B190F),
                  Color(0x062B190F),
                  Color(0x002B190F),
                  Color(0x002B190F),
                  Color(0x122B190F),
                ],
                stops: [0, .015, .04, .08, .14, .22, .93, 1],
              ),
            ),
          ),
          ]),
        ),
      );
}

/// A resting corner that is always a little lifted: tapping it turns the page.
class PageCorner extends StatelessWidget {
  const PageCorner({super.key, required this.paper, required this.under, required this.onTurn});

  final Color paper;

  /// Colour of the next page, which shows below the corner.
  final Color under;
  final VoidCallback onTurn;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTurn,
          child: CustomPaint(painter: _CornerPainter(paper, under), size: Size.infinite),
        ),
      );
}

class _CornerPainter extends CustomPainter {
  const _CornerPainter(this.paper, this.under);

  final Color paper, under;

  @override
  void paint(Canvas canvas, Size size) {
    // The same fold as a real turn, on a page of 100 × 100 of which this is the last 11 × 11.
    final unit = math.min(size.width, size.height) / 11;
    canvas
      ..save()
      ..translate(size.width - 100 * unit, size.height - 100 * unit)
      ..scale(unit);
    final fold = foldPage(const Offset(92.6, 93.8), const Offset(100, 100), 100, 100, radius: 1.8)!;
    final lifted = polygonPath(fold.lifted), flap = polygonPath(fold.flap);
    const shade = Color(0xFF26180F), light = Color(0xFFFFFCF4);
    canvas
      ..drawPath(lifted, Paint()..color = under)
      ..drawPath(lifted, Paint()..color = shade.withValues(alpha: .22))
      ..drawPath(
        flap,
        Paint()
          ..color = shade.withValues(alpha: .1)
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = .9,
      )
      ..drawPath(flap, Paint()..color = paper)
      ..drawPath(
        flap,
        Paint()
          ..shader = ui.Gradient.linear(
            fold.middle,
            fold.middle - fold.normal * fold.depth,
            [shade.withValues(alpha: .42), shade.withValues(alpha: .08), light.withValues(alpha: .4), shade.withValues(alpha: .05)],
            const [0, .25, .5, 1],
          ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.paper != paper || old.under != under;
}
