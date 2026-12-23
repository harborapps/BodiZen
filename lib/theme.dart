import 'package:flutter/material.dart';
import 'store.dart';

/// Look-and-feel settings that can change while the app is open.
final ValueNotifier<(ThemeMode, double)> look = ValueNotifier((ThemeMode.dark, 1.0));

void applyLook(Store p) {
  final m = p.getString('theme_mode') ?? 'dark';
  final mode = m == 'dark' ? ThemeMode.dark : m == 'light' ? ThemeMode.light : ThemeMode.system;
  final s = (p.getDouble('text_scale') ?? 1.0).clamp(0.85, 1.5).toDouble();
  look.value = (mode, s);
}

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color cardBg(BuildContext c) => isDark(c) ? const Color(0xFF1D2027) : Colors.white;
Color tint(BuildContext c, Color light) => isDark(c) ? Color.lerp(light, const Color(0xFF1D2027), 0.86)! : light;

/// Bold italic page headings, trainer style.
const pageTitle = TextStyle(fontSize: 26, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, letterSpacing: -0.4);

const _bgDark = Color(0xFF121419), _cardDark = Color(0xFF1D2027), _tealBright = Color(0xFF2BB3A3), _gold = Color(0xFFF2A516);

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  var scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF21877C), brightness: b);
  if (dark) {
    scheme = scheme.copyWith(
      primary: _tealBright,
      onPrimary: const Color(0xFF04201C),
      primaryContainer: const Color(0xFF17463F),
      onPrimaryContainer: const Color(0xFFBFF3EA),
      secondary: _gold,
      onSecondary: const Color(0xFF2A1A00),
      secondaryContainer: const Color(0xFF2B3039),
      onSecondaryContainer: Colors.white,
      surface: _bgDark,
      surfaceContainerLowest: const Color(0xFF0E1014),
      surfaceContainerLow: const Color(0xFF171A20),
      surfaceContainer: _cardDark,
      surfaceContainerHigh: const Color(0xFF242832),
      surfaceContainerHighest: const Color(0xFF2B3039),
      outlineVariant: const Color(0xFF2E333C),
    );
  }
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
  final heading = base.textTheme.apply(bodyColor: dark ? const Color(0xFFECEEF2) : null, displayColor: dark ? Colors.white : null);
  return base.copyWith(
    scaffoldBackgroundColor: dark ? _bgDark : const Color(0xFFFAF6EE),
    textTheme: heading.copyWith(
      headlineSmall: heading.headlineSmall?.copyWith(fontWeight: FontWeight.w900, fontStyle: FontStyle.italic),
      titleLarge: heading.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontStyle: FontStyle.italic),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? _bgDark : const Color(0xFFFAF6EE),
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, color: dark ? Colors.white : const Color(0xFF1B3B38)),
    ),
    cardTheme: CardThemeData(color: dark ? _cardDark : Colors.white, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF171A20) : null,
      indicatorColor: dark ? const Color(0xFF17463F) : null,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 12, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500)),
    ),
    tabBarTheme: TabBarThemeData(labelStyle: const TextStyle(fontWeight: FontWeight.w800), dividerColor: dark ? const Color(0xFF2E333C) : null),
    chipTheme: base.chipTheme.copyWith(backgroundColor: dark ? const Color(0xFF242832) : null, side: dark ? BorderSide.none : null, shape: const StadiumBorder()),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: const StadiumBorder(), textStyle: const TextStyle(fontWeight: FontWeight.w800))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: const StadiumBorder())),
    dividerTheme: DividerThemeData(color: dark ? const Color(0xFF2E333C) : null),
  );
}
