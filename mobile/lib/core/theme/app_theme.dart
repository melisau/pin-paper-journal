import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Builds Material 3 themes from the shared tokens.
abstract final class AppTheme {
  static const _headingFallback = ['Georgia', 'Noto Serif', 'serif'];
  static const _bodyFallback = ['Roboto', 'sans-serif'];

  static ThemeData light() => _build(AppPalette.light, Brightness.light);
  static ThemeData dark() => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.primary,
      onPrimary: p.primaryContrast,
      secondary: p.accent,
      onSecondary: p.text,
      error: p.danger,
      onError: brightness == Brightness.light ? Colors.white : p.bg,
      surface: p.surface,
      onSurface: p.text,
      onSurfaceVariant: p.textMuted,
      surfaceContainerHighest: p.surfaceMuted,
      surfaceContainer: p.surfaceMuted,
      outline: p.borderStrong,
      outlineVariant: p.border,
      shadow: p.shadow,
    );
    TextStyle s(double size, double lh, FontWeight w, {bool heading = false}) => TextStyle(
          fontSize: size,
          height: lh / size,
          fontWeight: w,
          color: p.text,
          fontFamily: heading ? AppFonts.heading : AppFonts.body,
          fontFamilyFallback: heading ? _headingFallback : _bodyFallback,
        );
    final text = TextTheme(
      headlineSmall: s(TypeScale.xl, TypeScale.xlLh, FontWeight.w600, heading: true),
      titleLarge: s(TypeScale.lg, TypeScale.lgLh, FontWeight.w600, heading: true),
      titleMedium: s(TypeScale.md, TypeScale.mdLh, FontWeight.w600),
      titleSmall: s(TypeScale.sm, TypeScale.smLh, FontWeight.w600),
      bodyLarge: s(TypeScale.md, TypeScale.mdLh, FontWeight.w400),
      bodyMedium: s(TypeScale.sm, TypeScale.smLh, FontWeight.w400),
      bodySmall: s(TypeScale.xs, TypeScale.xsLh, FontWeight.w400).copyWith(color: p.textMuted),
      labelLarge: s(TypeScale.sm, TypeScale.smLh, FontWeight.w600),
      labelMedium: s(TypeScale.xs, TypeScale.xsLh, FontWeight.w600),
    );
    final controlShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.control));
    const minSize = Size(Sizes.touchTarget, Sizes.touchTarget);
    return ThemeData(
      useMaterial3: true,
      fontFamily: AppFonts.body,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      textTheme: text,
      extensions: [AppColors(p)],
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: Sizes.topbar,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: p.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(Sizes.touchTarget, Sizes.controlLg),
          padding: const EdgeInsets.symmetric(horizontal: Space.s3),
          shape: controlShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(Sizes.touchTarget, Sizes.controlLg),
          padding: const EdgeInsets.symmetric(horizontal: Space.s3),
          shape: controlShape,
          side: BorderSide(color: p.borderStrong),
          foregroundColor: p.text,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: minSize, shape: controlShape),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: minSize)),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.s2, vertical: Space.s1_5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.input),
          borderSide: BorderSide(color: p.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.input),
          borderSide: BorderSide(color: p.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.input),
          borderSide: BorderSide(color: p.primary, width: 2),
        ),
        labelStyle: TextStyle(color: p.textMuted),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.sheet)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
      ),
      dividerTheme: DividerThemeData(color: p.border, space: 1, thickness: 1),
      pageTransitionsTheme: const PageTransitionsTheme(),
    );
  }
}

/// Token colours that have no Material slot (desk, strong border…).
class AppColors extends ThemeExtension<AppColors> {
  const AppColors(this.palette);
  final AppPalette palette;

  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()?.palette ?? AppPalette.light;

  @override
  AppColors copyWith({AppPalette? palette}) => AppColors(palette ?? this.palette);

  @override
  AppColors lerp(covariant AppColors? other, double t) => t < .5 ? this : (other ?? this);
}
