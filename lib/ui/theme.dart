import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../library/song.dart';

ThemeData appTheme(
  Color? seed,
  Brightness brightness, {
  bool pureBlack = false,
}) {
  var scheme = ColorScheme.fromSeed(
    seedColor: seed ?? const Color(0xFF6FA84B),
    brightness: brightness,
    dynamicSchemeVariant: seed == null
        ? DynamicSchemeVariant.neutral
        : DynamicSchemeVariant.tonalSpot,
  );
  if (pureBlack && brightness == Brightness.dark) {
    // Each container moves a step down, so they still stand apart.
    scheme = scheme.copyWith(
      surface: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: scheme.surfaceContainerLowest,
      surfaceContainer: scheme.surface,
      surfaceContainerHigh: scheme.surfaceContainerLow,
      surfaceContainerHighest: scheme.surfaceContainer,
    );
  }
  return ThemeData(
    colorScheme: scheme,
    // The desktop's own interface font, instead of a Roboto that may not be
    // installed.
    fontFamily: Platform.isLinux ? 'sans-serif' : null,
    splashFactory: InkSparkle.splashFactory,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
    popupMenuTheme: PopupMenuThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    ),
  );
}

/// The theme of everything on the player, which follows the app's brightness.
ThemeData playerTheme(Color? seed, Brightness brightness) =>
    appTheme(seed, brightness);

/// The ink on the player, from the brightness of the theme around it.
extension PlayerInk on BuildContext {
  bool get _lightPlayer => Theme.of(this).brightness == Brightness.light;

  Color get onPlayer =>
      _lightPlayer ? const Color(0xFF17161A) : const Color(0xFFF5F5F7);

  Color get onPlayerDim =>
      _lightPlayer ? const Color(0xB817161A) : const Color(0xB3F5F5F7);
}

/// The locale that makes CJK text use the glyphs of the song's language.
Locale? songLocale(Song song) {
  for (final tag in song.languages) {
    final code = languageCode(tag);
    if (code == null) continue;
    final traditional = RegExp(
      'hant|tw|hk|yue',
      caseSensitive: false,
    ).hasMatch(tag);
    return switch (code) {
      'zh' => Locale('zh', traditional ? 'TW' : 'CN'),
      _ => Locale(code),
    };
  }
  return null;
}

String formatDuration(Duration d) {
  final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
  final minutes = d.inMinutes % 60;
  return d.inHours > 0
      ? '${d.inHours}:${minutes.toString().padLeft(2, '0')}:$seconds'
      : '$minutes:$seconds';
}
