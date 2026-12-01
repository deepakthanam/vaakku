import 'package:material_ui/material_ui.dart';

/// A market price board: black on turmeric yellow for the one thing that
/// matters, plain white everywhere else. States carry an icon and words too.
abstract final class Tint {
  static const black = Color(0xFF111418);
  static const board = Color(0xFFFFC91F);
  static const paper = Color(0xFFFFFFFF);
  static const soft = Color(0xFFF0F2F4);
  static const line = Color(0xFFC3C9D0);
  static const quiet = Color(0xFF47505A);
  static const yes = Color(0xFF0A6B38);
  static const no = Color(0xFFB3121D);
  static const wait = Color(0xFF12458F);
}

const _fonts = ['NotoSans', 'NotoSansMalayalam', 'NotoSansDevanagari', 'NotoSansTamil'];

ThemeData vaakkuTheme(String lang) {
  final family = switch (lang) {
    'ml' => 'NotoSansMalayalam',
    'hi' => 'NotoSansDevanagari',
    'ta' => 'NotoSansTamil',
    _ => 'NotoSans',
  };
  // Latin and digits come first so numbers look the same in every language.
  final fallback = [family, ..._fonts.where((f) => f != 'NotoSans' && f != family)];
  const scheme = ColorScheme.light(
    primary: Tint.black,
    onPrimary: Tint.paper,
    secondary: Tint.board,
    onSecondary: Tint.black,
    surface: Tint.paper,
    onSurface: Tint.black,
    onSurfaceVariant: Tint.quiet,
    surfaceContainerHighest: Tint.soft,
    error: Tint.no,
    outline: Tint.quiet,
    outlineVariant: Tint.line,
  );
  TextStyle t(double size, FontWeight w, [double h = 1.25]) =>
      TextStyle(fontSize: size, fontWeight: w, height: h, color: Tint.black);
  const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8)));
  final label = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, fontFamily: 'NotoSans', fontFamilyFallback: fallback);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Tint.paper,
    fontFamily: 'NotoSans',
    fontFamilyFallback: fallback,
    splashFactory: InkRipple.splashFactory,
    textTheme: TextTheme(
      displayLarge: t(60, FontWeight.w800, 1.05),
      displayMedium: t(44, FontWeight.w800, 1.1),
      headlineMedium: t(30, FontWeight.w800, 1.2),
      titleLarge: t(24, FontWeight.w700),
      titleMedium: t(20, FontWeight.w700),
      bodyLarge: t(20, FontWeight.w500, 1.35),
      bodyMedium: t(18, FontWeight.w500, 1.35),
      labelLarge: t(20, FontWeight.w700),
      labelMedium: t(16, FontWeight.w600).copyWith(color: Tint.quiet),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Tint.paper,
      foregroundColor: Tint.black,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: label.copyWith(fontSize: 22, color: Tint.black),
    ),
    // Main action: black on yellow with a black edge, readable in sunlight.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Tint.board,
        foregroundColor: Tint.black,
        disabledBackgroundColor: Tint.soft,
        minimumSize: const Size(64, 64),
        shape: shape,
        side: const BorderSide(color: Tint.black, width: 2),
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Tint.black,
        minimumSize: const Size(64, 64),
        shape: shape,
        side: const BorderSide(color: Tint.black, width: 2),
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Tint.black,
        minimumSize: const Size(56, 56),
        textStyle: label.copyWith(fontSize: 18, decoration: TextDecoration.underline),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: OutlineInputBorder(borderSide: BorderSide(color: Tint.black, width: 2)),
      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Tint.black, width: 1.5)),
      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Tint.wait, width: 3)),
      labelStyle: TextStyle(fontSize: 18, color: Tint.quiet),
    ),
    dividerTheme: const DividerThemeData(color: Tint.line, thickness: 1, space: 1),
  );
}
