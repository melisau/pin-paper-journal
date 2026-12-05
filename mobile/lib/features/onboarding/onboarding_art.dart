/// Decorative paper collages for the intro screens. Built from widgets (no
/// image assets except a journal cover), so they stay crisp at any size and
/// follow the theme. [shift] is the page offset (-1…1) used for parallax.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';

enum OnboardingArtKind { journal, photos, visionBoard, privacy }

/// Collage colours shared by all four illustrations (paper stays paper in dark mode).
abstract final class _Art {
  static const paper = PaperColors.defaultPaper;
  static const ink = PaperColors.defaultInk;
  static const line = Color(0xFFE6DCCD);
  static const tapeRose = Color(0xB3E7B7AE);
  static const tapeSage = Color(0xB3E8C8C7);
  static const tapeGold = Color(0xB3E9D29A);
  static const cork = Color(0xFFC9A57A);
  static const corkDark = Color(0xFFB08A5E);
  static const pinRed = Color(0xFFC8574D);
  static const pinBlue = Color(0xFF5E7FA3);
  static const pinGold = Color(0xFFD9A93E);
  static const sunset = [Color(0xFFF5C9A0), Color(0xFFE79A8A), Color(0xFF9E8AB8)];
  static const sea = Color(0xFF7FA5B5);
}

class OnboardingArt extends StatelessWidget {
  const OnboardingArt({super.key, required this.kind, this.shift = 0});

  final OnboardingArtKind kind;
  final double shift;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final layers = switch (kind) {
      OnboardingArtKind.journal => _journal(palette),
      OnboardingArtKind.photos => _photos(palette),
      OnboardingArtKind.visionBoard => _visionBoard(palette),
      OnboardingArtKind.privacy => _privacy(palette),
    };
    return ExcludeSemantics(
      child: FittedBox(
        child: SizedBox.square(
          dimension: 320,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Soft halo behind each collage.
              Positioned.fill(
                child: Transform.translate(
                  offset: Offset(shift * 24, 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [palette.accent.withValues(alpha: .55), palette.accent.withValues(alpha: 0)]),
                    ),
                  ),
                ),
              ),
              for (final layer in layers)
                Positioned(
                  left: layer.left,
                  top: layer.top,
                  child: Transform.translate(
                    offset: Offset(shift * layer.depth * 120, 0),
                    child: Transform.rotate(angle: layer.angle * math.pi / 180, child: layer.child),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<_Layer> _journal(AppPalette p) => [
        _Layer(
          left: 34,
          top: 46,
          angle: -8,
          depth: .2,
          child: _Shadowed(
            radius: 10,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset('assets/covers/journal-3.webp', width: 150, height: 210, fit: BoxFit.cover),
            ),
          ),
        ),
        _Layer(
          left: 112,
          top: 64,
          angle: 4,
          depth: .5,
          child: _PaperSheet(
            width: 170,
            height: 210,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(width: 72, height: 10, decoration: _pill(_Art.ink.withValues(alpha: .75))),
                  const SizedBox(height: 16),
                  for (final w in [128.0, 112.0, 136.0, 96.0, 120.0]) ...[
                    Container(width: w, height: 6, decoration: _pill(_Art.ink.withValues(alpha: .22))),
                    const SizedBox(height: 12),
                  ],
                  const Spacer(),
                  Row(children: [
                    _Sticker(icon: Icons.favorite_rounded, color: const Color(0xFFD98C8C), size: 28),
                    const SizedBox(width: 8),
                    _Sticker(icon: Icons.local_florist_rounded, color: const Color(0xFF91A58F), size: 28),
                  ]),
                ],
              ),
            ),
          ),
        ),
        const _Layer(left: 168, top: 50, angle: -6, depth: .8, child: _Tape(color: _Art.tapeRose, width: 76)),
        _Layer(
          left: 230,
          top: 206,
          angle: 10,
          depth: 1,
          child: _Sticker(icon: Icons.star_rounded, color: const Color(0xFFD9BD72), size: 48),
        ),
        const _Layer(left: 52, top: 236, angle: 0, depth: .9, child: _Pen()),
      ];

  List<_Layer> _photos(AppPalette p) => [
        const _Layer(
          left: 40,
          top: 40,
          angle: -7,
          depth: .3,
          child: _Polaroid(
            width: 150,
            photo: _SunsetPhoto(width: 130, height: 120),
          ),
        ),
        _Layer(
          left: 150,
          top: 118,
          angle: 6,
          depth: .6,
          child: _Shadowed(
            radius: 10,
            child: Container(
              width: 140,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: PaperColors.joyCard, borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(width: 64, height: 8, decoration: _pill(_Art.ink.withValues(alpha: .7))),
                  const SizedBox(height: 12),
                  for (final done in [true, true, false]) ...[
                    Row(children: [
                      Icon(done ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 16, color: _Art.ink),
                      const SizedBox(width: 8),
                      Container(width: done ? 64 : 52, height: 6, decoration: _pill(_Art.ink.withValues(alpha: .3))),
                    ]),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ),
        ),
        const _Layer(left: 98, top: 26, angle: 8, depth: .8, child: _Tape(color: _Art.tapeSage, width: 64)),
        const _Layer(left: 32, top: 210, angle: -12, depth: 1, child: _Sticker(icon: Icons.wb_sunny_rounded, color: Color(0xFFE5A95C), size: 52)),
        const _Layer(left: 238, top: 64, angle: 12, depth: 1.1, child: _Sticker(icon: Icons.favorite_rounded, color: Color(0xFFD98C8C), size: 44)),
        const _Layer(left: 116, top: 250, angle: 0, depth: .9, child: _Sticker(icon: Icons.local_cafe_rounded, color: Color(0xFFB5917F), size: 40)),
      ];

  List<_Layer> _visionBoard(AppPalette p) => [
        _Layer(
          left: 20,
          top: 36,
          angle: -2,
          depth: .15,
          child: Container(
            width: 280,
            height: 236,
            decoration: BoxDecoration(
              color: _Art.cork,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF8E6B45), width: 6),
              boxShadow: [BoxShadow(color: p.shadow, blurRadius: 16, offset: const Offset(0, 8))],
            ),
            child: CustomPaint(painter: _CorkPainter()),
          ),
        ),
        const _Layer(
          left: 40,
          top: 58,
          angle: -6,
          depth: .5,
          child: _Pinned(pin: _Art.pinRed, child: _Polaroid(width: 104, photo: _SeaPhoto(width: 88, height: 72))),
        ),
        _Layer(
          left: 160,
          top: 60,
          angle: 5,
          depth: .6,
          child: _Pinned(
            pin: _Art.pinBlue,
            child: _GoalCard(color: const Color(0xFFF3E3D3), icon: Icons.flight_takeoff_rounded, iconColor: const Color(0xFF965966)),
          ),
        ),
        const _Layer(
          left: 150,
          top: 168,
          angle: -4,
          depth: .75,
          child: _Pinned(pin: _Art.pinGold, child: _GoalCard(color: Color(0xFFF0E5DD), icon: Icons.self_improvement_rounded, iconColor: Color(0xFF965966))),
        ),
        const _Layer(left: 44, top: 196, angle: 3, depth: .9, child: _Affirmation()),
        const _Layer(left: 250, top: 22, angle: 14, depth: 1.1, child: _Sticker(icon: Icons.auto_awesome_rounded, color: Color(0xFFD9BD72), size: 48)),
      ];

  List<_Layer> _privacy(AppPalette p) => [
        _Layer(
          left: 56,
          top: 48,
          angle: -5,
          depth: .3,
          child: _PaperSheet(
            width: 168,
            height: 216,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(width: 80, height: 10, decoration: _pill(_Art.ink.withValues(alpha: .75))),
                  const SizedBox(height: 16),
                  // Encrypted text: short scrambled dashes.
                  for (var row = 0; row < 6; row++) ...[
                    Wrap(spacing: 4, children: [
                      for (var i = 0; i < 6; i++)
                        Container(width: 8.0 + ((row * 7 + i * 5) % 4) * 4, height: 6, decoration: _pill(_Art.ink.withValues(alpha: .2))),
                    ]),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
        ),
        const _Layer(left: 112, top: 36, angle: -10, depth: .6, child: _Tape(color: _Art.tapeGold, width: 64)),
        _Layer(
          left: 172,
          top: 150,
          angle: 0,
          depth: .9,
          child: Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: p.primary,
              shape: BoxShape.circle,
              border: Border.all(color: p.surface, width: 6),
              boxShadow: [BoxShadow(color: p.shadow, blurRadius: 20, offset: const Offset(0, 10))],
            ),
            child: Icon(Icons.lock_rounded, size: 48, color: p.primaryContrast),
          ),
        ),
        _Layer(left: 32, top: 236, angle: -8, depth: 1, child: _DeviceChip(icon: Icons.phone_iphone_rounded, palette: p)),
        _Layer(left: 236, top: 52, angle: 8, depth: 1.1, child: _DeviceChip(icon: Icons.laptop_mac_rounded, palette: p)),
      ];
}

BoxDecoration _pill(Color color) => BoxDecoration(color: color, borderRadius: BorderRadius.circular(Radii.pill));

class _Layer {
  const _Layer({required this.left, required this.top, required this.angle, required this.depth, required this.child});

  final double left, top, angle, depth;
  final Widget child;
}

class _Shadowed extends StatelessWidget {
  const _Shadowed({required this.child, this.radius = 4});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [BoxShadow(color: AppColors.of(context).shadow, blurRadius: 16, offset: const Offset(0, 8))],
        ),
        child: child,
      );
}

class _PaperSheet extends StatelessWidget {
  const _PaperSheet({required this.width, required this.height, required this.child});

  final double width, height;
  final Widget child;

  @override
  Widget build(BuildContext context) => _Shadowed(
        radius: 6,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: _Art.paper,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: _Art.line),
          ),
          child: CustomPaint(painter: _RulePainter(), child: child),
        ),
      );
}

class _RulePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _Art.line.withValues(alpha: .6)
      ..strokeWidth = 1;
    for (double y = 20; y < size.height; y += 18) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Tape extends StatelessWidget {
  const _Tape({required this.color, required this.width});

  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: 24,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      );
}

class _Sticker extends StatelessWidget {
  const _Sticker({required this.icon, required this.color, required this.size});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: AppColors.of(context).shadow, blurRadius: 6, offset: const Offset(0, 3))],
        ),
        child: Icon(icon, size: size * .62, color: color),
      );
}

class _Pen extends StatelessWidget {
  const _Pen();

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: -0.5,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 110, height: 12, decoration: BoxDecoration(color: const Color(0xFF965966), borderRadius: BorderRadius.circular(6))),
          Container(width: 16, height: 8, decoration: const BoxDecoration(color: Color(0xFFD9BD72), borderRadius: BorderRadius.horizontal(right: Radius.circular(8)))),
        ]),
      );
}

class _Polaroid extends StatelessWidget {
  const _Polaroid({required this.width, required this.photo});

  final double width;
  final Widget photo;

  @override
  Widget build(BuildContext context) => _Shadowed(
        radius: 2,
        child: Container(
          width: width,
          padding: EdgeInsets.fromLTRB(width * .067, width * .067, width * .067, width * .2),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2)),
          child: photo,
        ),
      );
}

class _SunsetPhoto extends StatelessWidget {
  const _SunsetPhoto({required this.width, required this.height});

  final double width, height;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _Art.sunset),
        ),
        child: Stack(children: [
          Positioned(
            left: width * .55,
            top: height * .3,
            child: Container(width: width * .22, height: width * .22, decoration: const BoxDecoration(color: Color(0xFFFFF1D6), shape: BoxShape.circle)),
          ),
          Positioned(left: 0, right: 0, bottom: 0, height: height * .32, child: Container(color: _Art.sea)),
        ]),
      );
}

class _SeaPhoto extends StatelessWidget {
  const _SeaPhoto({required this.width, required this.height});

  final double width, height;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFBFD8E0), Color(0xFF7FA5B5)]),
        ),
        child: Align(
          alignment: const Alignment(0, .5),
          child: Icon(Icons.sailing_rounded, size: height * .5, color: Colors.white.withValues(alpha: .9)),
        ),
      );
}

class _Pinned extends StatelessWidget {
  const _Pinned({required this.pin, required this.child});

  final Color pin;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        child,
        Positioned(
          top: -6,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: pin,
                shape: BoxShape.circle,
                boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(1, 2))],
              ),
            ),
          ),
        ),
      ]);
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.color, required this.icon, required this.iconColor});

  final Color color;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) => _Shadowed(
        radius: 4,
        child: Container(
          width: 112,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 24, color: iconColor),
            const SizedBox(height: 8),
            Container(width: 72, height: 7, decoration: _pill(_Art.ink.withValues(alpha: .7))),
            const SizedBox(height: 8),
            Container(width: 80, height: 5, decoration: _pill(_Art.ink.withValues(alpha: .25))),
            const SizedBox(height: 4),
            Container(width: 56, height: 5, decoration: _pill(_Art.ink.withValues(alpha: .25))),
          ]),
        ),
      );
}

class _Affirmation extends StatelessWidget {
  const _Affirmation();

  @override
  Widget build(BuildContext context) => _Shadowed(
        radius: 2,
        child: Container(
          width: 96,
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          color: _Art.paper,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(width: 64, height: 6, decoration: _pill(const Color(0xFFA96F69))),
            const SizedBox(height: 6),
            Container(width: 44, height: 6, decoration: _pill(const Color(0xFFA96F69))),
          ]),
        ),
      );
}

class _DeviceChip extends StatelessWidget {
  const _DeviceChip({required this.icon, required this.palette});

  final IconData icon;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) => Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border),
          boxShadow: [BoxShadow(color: palette.shadow, blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Icon(icon, size: 28, color: palette.primary),
      );
}

class _CorkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final paint = Paint()..color = _Art.corkDark.withValues(alpha: .45);
    for (var i = 0; i < 260; i++) {
      canvas.drawCircle(Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height), rnd.nextDouble() * 1.6 + .4, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
