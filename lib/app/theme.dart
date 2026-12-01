// theme.dart
//
// Shared tokens for every screen. Brand: Qash navy (#142566) and orange
// (#F97316, --mainColorOrange in the web backoffice). Neutrals are cool,
// navy-tinted greys so the orange is the only warm colour on screen.
//
// Shape rule: buttons and chips are pills, cards are [radiusCard], inputs
// are [radiusField]. Orange buttons carry white text by product choice
// (2.8:1 on #F97316, under WCAG AA; navy text would be 5:1).

import 'package:flutter/material.dart';

/// Semantic state colours (printer/server health). Only for status, never decoration.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  final Color ok, okContainer, warn, warnContainer, bad, badContainer;

  const StatusColors({
    required this.ok,
    required this.okContainer,
    required this.warn,
    required this.warnContainer,
    required this.bad,
    required this.badContainer,
  });

  @override
  StatusColors copyWith() => this;

  @override
  StatusColors lerp(StatusColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return StatusColors(
      ok: l(ok, other.ok),
      okContainer: l(okContainer, other.okContainer),
      warn: l(warn, other.warn),
      warnContainer: l(warnContainer, other.warnContainer),
      bad: l(bad, other.bad),
      badContainer: l(badContainer, other.badContainer),
    );
  }
}

class AppTheme {
  static const brandOrange = Color(0xFFF97316);
  static const brandNavy = Color(0xFF142566);
  static const radiusCard = 20.0;
  static const radiusField = 14.0;
  static const fontFamily = 'PlusJakartaSans';

  /// Brand logo for the current brightness: [kind] is 'main_logo' (mark +
  /// wordmark, stacked) or 'logotype' (wordmark). Files in assets/brand/.
  static String logo(BuildContext context, String kind) =>
      'assets/brand/${kind}_${Theme.of(context).brightness == Brightness.dark ? 'white' : 'navy'}.png';

  static StatusColors status(BuildContext context) =>
      Theme.of(context).extension<StatusColors>()!;

  static ThemeData light() => _build(
        const ColorScheme(
          brightness: Brightness.light,
          primary: brandOrange,
          onPrimary: Colors.white,
          primaryContainer: Color(0xFFFFE8D6),
          onPrimaryContainer: Color(0xFF7A2E00),
          secondary: brandNavy,
          onSecondary: Colors.white,
          secondaryContainer: Color(0xFFE4E8F7),
          onSecondaryContainer: brandNavy,
          tertiary: brandNavy,
          onTertiary: Colors.white,
          error: Color(0xFFD12F2F),
          onError: Colors.white,
          errorContainer: Color(0xFFFDE7E7),
          onErrorContainer: Color(0xFF8A1414),
          surface: Color(0xFFF4F6FA),
          onSurface: Color(0xFF141A2E),
          onSurfaceVariant: Color(0xFF5A6377),
          surfaceContainerLowest: Color(0xFFFDFDFE),
          surfaceContainerLow: Color(0xFFF9FAFC),
          surfaceContainer: Color(0xFFEFF2F7),
          surfaceContainerHigh: Color(0xFFE9EDF4),
          surfaceContainerHighest: Color(0xFFE3E8F0),
          outline: Color(0xFFB6BDCC),
          outlineVariant: Color(0xFFE1E5ED),
          inverseSurface: Color(0xFF1B2133),
          onInverseSurface: Color(0xFFEEF1F7),
          inversePrimary: Color(0xFFFFB47E),
          shadow: Color(0xFF0B1230),
          scrim: Color(0xFF0B1230),
        ),
        const StatusColors(
          ok: Color(0xFF15803D),
          okContainer: Color(0xFFDCF5E4),
          warn: Color(0xFFB45309),
          warnContainer: Color(0xFFFEF0D7),
          bad: Color(0xFFD12F2F),
          badContainer: Color(0xFFFDE7E7),
        ),
      );

  static ThemeData dark() => _build(
        const ColorScheme(
          brightness: Brightness.dark,
          primary: Color(0xFFFB8A3C),
          onPrimary: Colors.white,
          primaryContainer: Color(0xFF4A2209),
          onPrimaryContainer: Color(0xFFFFD2B0),
          secondary: Color(0xFFB9C4FF),
          onSecondary: Color(0xFF0C1022),
          secondaryContainer: Color(0xFF1E2A5C),
          onSecondaryContainer: Color(0xFFDDE2FF),
          tertiary: Color(0xFFB9C4FF),
          onTertiary: Color(0xFF0C1022),
          error: Color(0xFFFF8A80),
          onError: Color(0xFF3B0A0A),
          errorContainer: Color(0xFF4A1414),
          onErrorContainer: Color(0xFFFFD6D2),
          surface: Color(0xFF0B0F1F),
          onSurface: Color(0xFFE8EBF4),
          onSurfaceVariant: Color(0xFFA2AAC0),
          surfaceContainerLowest: Color(0xFF121731),
          surfaceContainerLow: Color(0xFF141A33),
          surfaceContainer: Color(0xFF171E3A),
          surfaceContainerHigh: Color(0xFF1C2343),
          surfaceContainerHighest: Color(0xFF232B4E),
          outline: Color(0xFF4A5478),
          outlineVariant: Color(0xFF262E50),
          inverseSurface: Color(0xFFE8EBF4),
          onInverseSurface: Color(0xFF141A2E),
          inversePrimary: brandOrange,
          shadow: Colors.black,
          scrim: Colors.black,
        ),
        const StatusColors(
          ok: Color(0xFF5BD68A),
          okContainer: Color(0xFF0F3320),
          warn: Color(0xFFF5B45A),
          warnContainer: Color(0xFF3A2709),
          bad: Color(0xFFFF8A80),
          badContainer: Color(0xFF4A1414),
        ),
      );

  static ThemeData _build(ColorScheme scheme, StatusColors status) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
    );
    final text = base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.6),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4),
      titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.45),
      bodySmall: base.textTheme.bodySmall?.copyWith(height: 1.4),
    ).apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    final pill = WidgetStateProperty.all(const StadiumBorder());
    final buttonPadding = WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 24, vertical: 16));
    final buttonText = WidgetStateProperty.all(
      const TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w700, fontSize: 15.5),
    );
    final buttonMin = WidgetStateProperty.all(const Size(64, 52));

    return base.copyWith(
      textTheme: text,
      extensions: [status],
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          shape: pill,
          padding: buttonPadding,
          textStyle: buttonText,
          minimumSize: buttonMin,
          elevation: WidgetStateProperty.all(0),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: pill,
          padding: buttonPadding,
          textStyle: buttonText,
          minimumSize: buttonMin,
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? scheme.onSurface.withValues(alpha: 0.38) : scheme.onSurface,
          ),
          side: WidgetStateProperty.resolveWith(
            (s) => BorderSide(color: s.contains(WidgetState.disabled) ? scheme.outlineVariant : scheme.outline),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          shape: pill,
          textStyle: buttonText,
          foregroundColor: WidgetStateProperty.all(scheme.brightness == Brightness.light ? scheme.secondary : scheme.primary),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(foregroundColor: WidgetStateProperty.all(scheme.onSurfaceVariant)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: const StadiumBorder(),
        height: 72,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontFamily: fontFamily,
              fontSize: 12.5,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: s.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
            )),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              color: s.contains(WidgetState.selected) ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
            )),
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        color: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: scheme.shadow.withValues(alpha: 0.18),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusCard + 4)),
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(radiusCard + 8))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(fontFamily: fontFamily, color: scheme.onInverseSurface, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusField)),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1, thickness: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    );
  }
}
