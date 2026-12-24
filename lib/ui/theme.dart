import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../library/song.dart';

List<String>? _fallback;

/// Paths need not be valid UTF-8.
const _anyBytes = Utf8Codec(allowMalformed: true);

/// Names the Linux desktop's font for Chinese, Japanese, and Korean.
/// Without a name, the engine searches every installed font again for each text in them.
Future<void> findFallbackFont() async {
  if (!Platform.isLinux) return;
  try {
    final found = await Future.wait([
      for (final query in const [
        // The desktop's own choice, whose shapes serve text of no known language
        'charset=4e2d',
        'charset=4e2d:lang=zh-cn',
        'charset=4e2d:lang=zh-tw',
        'charset=3042:lang=ja',
        'charset=ac00:lang=ko',
      ])
        Process.run('fc-match', stdoutEncoding: _anyBytes, [
          '-f',
          r'%{family[0]}\n%{file}',
          'sans-serif:$query',
        ]),
    ]);
    if (found.any((result) => result.exitCode != 0)) return;
    final fonts = [for (final result in found) '${result.stdout}'.split('\n')];
    // Only a font that covers them all draws each language's own shapes; a separate one would draw them for the others too.
    if (fonts.map((font) => font.last).toSet().length > 1) return;
    _fallback = [fonts.first.first];
  } on ProcessException {
    return;
  }
}

ThemeData appTheme(
  ColorScheme? cover,
  Brightness brightness, {
  bool pureBlack = false,
}) {
  var scheme =
      cover ??
      ColorScheme.fromSeed(seedColor: Colors.purple, brightness: brightness);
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
    // The desktop's own interface font, instead of a Roboto that may not be installed.
    fontFamily: Platform.isLinux ? 'sans-serif' : null,
    fontFamilyFallback: _fallback,
    splashFactory: InkSparkle.splashFactory,
    // Material 3's current slider, with its handle and gapped track.
    // The flag is deprecated only to become the default, and is the one way in.
    // ignore: deprecated_member_use
    sliderTheme: const SliderThemeData(year2023: false),
    // Material 3 Expressive wherever material_ui has it
    iconButtonTheme: const IconButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    filledButtonTheme: const FilledButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    elevatedButtonTheme: const ElevatedButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    outlinedButtonTheme: const OutlinedButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    textButtonTheme: const TextButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    appBarTheme: AppBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
    ),
    // The one drawer stays beside the page, so it is square, unlike one that slides over.
    drawerTheme: const DrawerThemeData(shape: RoundedRectangleBorder()),
    bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
  );
}

/// The ink on the player, from the theme its cover seeds.
extension PlayerInk on BuildContext {
  Color get onPlayer => Theme.of(this).colorScheme.onSurface;

  Color get onPlayerDim => Theme.of(this).colorScheme.onSurfaceVariant;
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
