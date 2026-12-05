/// Mirrors app/styles/tokens.css and the colour roles in app/themes.css.
/// Keep both files in step (SHARED_CONTRACT.md §7).
library;

import 'package:material_ui/material_ui.dart';

/// 8 px grid (4 px only inside small controls).
abstract final class Space {
  static const double half = 4;
  static const double s1 = 8;
  static const double s1_5 = 12;
  static const double s2 = 16;
  static const double s3 = 24;
  static const double s4 = 32;
  static const double s5 = 40;
  static const double s6 = 48;
  static const double s8 = 64;
}

abstract final class Sizes {
  static const double controlSm = 32;
  static const double controlMd = 40;
  static const double controlLg = 48;
  static const double touchTarget = 44;
  static const double iconSm = 16;
  static const double iconMd = 20;
  static const double iconLg = 24;
  static const double topbar = 64;
}

abstract final class Radii {
  static const double input = 8;
  static const double control = 8;
  static const double card = 12;
  static const double sheet = 16;
  static const double pill = 999;
}

abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration panel = Duration(milliseconds: 220);
  static const Curve easeOut = Cubic(.2, .8, .2, 1);
  static const Curve easeIn = Cubic(.4, 0, 1, 1);
}

/// Type scale: size / line height in multiples of 4.
abstract final class TypeScale {
  static const double xs = 12, xsLh = 16;
  static const double sm = 14, smLh = 20;
  static const double md = 16, mdLh = 24;
  static const double lg = 20, lgLh = 28;
  static const double xl = 24, xlLh = 32;
}

@immutable
class AppPalette {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.text,
    required this.textMuted,
    required this.border,
    required this.borderStrong,
    required this.primary,
    required this.primaryContrast,
    required this.accent,
    required this.danger,
    required this.desk,
    required this.shadow,
  });

  final Color bg, surface, surfaceMuted, text, textMuted, border, borderStrong;
  final Color primary, primaryContrast, accent, danger, desk, shadow;

  /// Sage light theme.
  static const light = AppPalette(
    bg: Color(0xFFEEF3EC),
    surface: Color(0xFFFBFCF7),
    surfaceMuted: Color(0xFFE3ECDF),
    text: Color(0xFF24362D),
    textMuted: Color(0xFF54685B),
    border: Color(0xFFBACBBB),
    borderStrong: Color(0xFF7A8F7F),
    primary: Color(0xFF345C4B),
    primaryContrast: Color(0xFFFFFFFF),
    accent: Color(0xFFB8CBB6),
    danger: Color(0xFFA83D3D),
    desk: Color(0xFFE4EBDF),
    shadow: Color(0x1824362D),
  );

  /// Navy and gold dark theme.
  static const dark = AppPalette(
    bg: Color(0xFF1D2533),
    surface: Color(0xFF2A3545),
    surfaceMuted: Color(0xFF344154),
    text: Color(0xFFF5EFE4),
    textMuted: Color(0xFFC2CAD5),
    border: Color(0xFF536174),
    borderStrong: Color(0xFF8392A6),
    primary: Color(0xFFD9BA83),
    primaryContrast: Color(0xFF1D2533),
    accent: Color(0xFFB9AECF),
    danger: Color(0xFFFFAAAA),
    desk: Color(0xFF18212E),
    shadow: Color(0x40000000),
  );
}

/// Paper and ink colours from components/journal-editor/editor-defaults.ts.
abstract final class PaperColors {
  static const defaultPaper = Color(0xFFFFFDF7);
  static const defaultInk = Color(0xFF66564B);
  static const joyCard = Color(0xFFEEE2A9);
  static const templateBorder = Color(0xFFCDBFB1);
  static const papers = <String, Color>{
    'Pure white': Color(0xFFFFFFFF),
    'Soft ivory': Color(0xFFFFFAF0),
    'Enzo': Color(0xFFE8DFD0),
    'Midnight black': Color(0xFF11100F),
  };
  static const inks = <Color>[
    Color(0xFF5B4B43), Color(0xFFA96F69), Color(0xFFD79B9B), Color(0xFFD9BD72),
    Color(0xFF91A58F), Color(0xFF86A7B2), Color(0xFF9485A7), Color(0xFFB5917F),
  ];
}

Color parseHexColor(Object? value, Color fallback) {
  if (value is! String) return fallback;
  final hex = value.replaceFirst('#', '');
  if (!RegExp(r'^([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(hex)) return fallback;
  final argb = hex.length == 6 ? 'FF$hex' : '${hex.substring(6)}${hex.substring(0, 6)}';
  return Color(int.parse(argb, radix: 16));
}

String colorToHex(Color color) {
  String two(double c) => (c * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${two(color.r)}${two(color.g)}${two(color.b)}';
}
