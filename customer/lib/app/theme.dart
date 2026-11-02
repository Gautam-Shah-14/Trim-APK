import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

export 'tokens.dart';

/// Light/dark ThemeData built from the Trim brand-kit tokens (tokens.dart).
///
/// Divergences from brand-kit/tokens.dart's own TrimTheme: fonts come from the
/// google_fonts package at runtime (cached on device) instead of bundled
/// families; buttons use FilledButton with 12px radius and 52px height for
/// large tap targets; cards/sheets use radius-lg 16.
class AppTheme {
  /// Tests switch this off so google_fonts never touches the network.
  static bool fontsEnabled = true;

  static ThemeData light() => _build(TrimPalette.light, Brightness.light);
  static ThemeData dark() => _build(TrimPalette.dark, Brightness.dark);

  static TextStyle _h(TextStyle s) => fontsEnabled
      ? GoogleFonts.plusJakartaSans(textStyle: s.copyWith(fontFamily: null))
      : s.copyWith(fontFamily: null);
  static TextStyle _b(TextStyle s) => fontsEnabled
      ? GoogleFonts.inter(textStyle: s.copyWith(fontFamily: null))
      : s.copyWith(fontFamily: null);

  static ThemeData _build(TrimPalette p, Brightness br) {
    final scheme = ColorScheme(
      brightness: br,
      primary: p.amber,
      onPrimary: p.onAmber,
      secondary: p.amberDeep,
      onSecondary: p.onSolid,
      error: p.danger,
      onError: p.onSolid,
      surface: p.surface,
      onSurface: p.ink,
      surfaceContainerHighest: p.surfaceWarm,
      surfaceContainerHigh: p.surfaceWarm,
      surfaceContainer: p.surfaceWarm,
      onSurfaceVariant: p.inkMuted,
      outline: p.lineStrong,
      outlineVariant: p.line,
    );
    final text = TextTheme(
      displayMedium: _h(TrimText.display.copyWith(color: p.ink)),
      headlineLarge: _h(TrimText.h1.copyWith(color: p.ink)),
      headlineMedium: _h(TrimText.h2.copyWith(color: p.ink)),
      headlineSmall: _h(TrimText.h3.copyWith(color: p.ink)),
      titleLarge: _h(TrimText.h3.copyWith(color: p.ink)),
      titleMedium: _h(TrimText.title.copyWith(color: p.ink)),
      titleSmall: _h(TrimText.title.copyWith(color: p.ink, fontSize: 14)),
      bodyLarge: _b(TrimText.body.copyWith(color: p.ink)),
      bodyMedium: _b(TrimText.bodySmall.copyWith(color: p.ink)),
      bodySmall: _b(TrimText.caption.copyWith(color: p.inkMuted)),
      labelLarge: _h(TrimText.button.copyWith(color: p.onAmber)),
      labelMedium: _b(TrimText.caption.copyWith(color: p.inkMuted)),
    );
    final r12 = RoundedRectangleBorder(borderRadius: TrimRadius.mdAll);
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: TrimRadius.mdAll, borderSide: BorderSide(color: c, width: w));
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: text,
      scaffoldBackgroundColor: p.surface,
      dividerColor: p.line,
      focusColor: p.focus,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: p.surface,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(fontSize: 20),
      ),
      cardTheme: CardThemeData(
        color: p.surfaceRaised == p.surface ? p.surfaceWarm : p.surfaceRaised,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: TrimRadius.lgAll, side: BorderSide(color: p.line)),
      ),
      dividerTheme: DividerThemeData(color: p.line, space: 1),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(TrimRadius.lg))),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.amber,
          foregroundColor: p.onAmber,
          disabledBackgroundColor: p.line,
          minimumSize: const Size.fromHeight(52),
          shape: r12,
          textStyle: text.labelLarge?.copyWith(fontSize: 16, color: p.onAmber),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.ink,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(color: p.lineStrong),
          shape: r12,
          textStyle: text.labelLarge?.copyWith(fontSize: 16, color: p.ink),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.amberDeep,
          minimumSize: const Size(48, 48),
          textStyle: text.labelLarge?.copyWith(color: p.amberDeep),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceRaised,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: border(p.lineStrong),
        enabledBorder: border(p.lineStrong),
        focusedBorder: border(p.focus, 2),
        errorBorder: border(p.danger),
        focusedErrorBorder: border(p.danger, 2),
        labelStyle: TextStyle(color: p.inkMuted),
        hintStyle: TextStyle(color: p.inkMuted),
        errorStyle: TextStyle(color: p.danger),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surfaceRaised,
        selectedColor: p.amber,
        labelStyle: text.bodyMedium,
        secondaryLabelStyle: text.bodyMedium?.copyWith(color: p.onAmber),
        checkmarkColor: p.onAmber,
        side: BorderSide(color: p.lineStrong),
        shape: const StadiumBorder(),
        showCheckmark: true,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surfaceRaised,
        indicatorColor: p.amber,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? p.onAmber : p.inkMuted)),
        labelTextStyle: WidgetStatePropertyAll(text.labelMedium?.copyWith(color: p.ink)),
      ),
      snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: r12),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.amberDeep),
    );
  }
}

/// Convenience palette lookup from context (follows the active brightness).
extension PaletteX on BuildContext {
  TrimPalette get pal =>
      Theme.of(this).brightness == Brightness.dark ? TrimPalette.dark : TrimPalette.light;
}
