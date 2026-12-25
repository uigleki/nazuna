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

/// Seeds the colors of what plays when its cover has none of its own.
const Color themeSeed = Colors.purple;

final _neutral = {for (final b in Brightness.values) b: _neutralFrom(b)};

ColorScheme _neutralFrom(Brightness brightness) {
  final gray = ColorScheme.fromSeed(
    seedColor: themeSeed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
  );
  final surface = brightness == Brightness.light ? Colors.white : gray.surface;
  return gray.copyWith(
    surface: surface,
    // One black, that of the text, instead of a deeper one for controls
    primary: gray.onSurface,
    onPrimary: surface,
    // Material's are as strong as its buttons, too much for a whole row
    primaryContainer: gray.secondaryContainer,
    onPrimaryContainer: gray.onSecondaryContainer,
  );
}

/// The colors of the app, for the covers to stand out: black, white and gray.
/// An [Accent] gives the controls in it those of the cover.
ColorScheme neutralScheme(Brightness brightness, {bool pureBlack = false}) {
  final scheme = _neutral[brightness]!;
  if (pureBlack && brightness == Brightness.dark) {
    // Each container moves a step down, so they still stand apart.
    return scheme.copyWith(
      surface: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: scheme.surfaceContainerLowest,
      surfaceContainer: scheme.surface,
      surfaceContainerHigh: scheme.surfaceContainerLow,
      surfaceContainerHighest: scheme.surfaceContainer,
    );
  }
  return scheme;
}

ThemeData appTheme(ColorScheme scheme) {
  // The dark ones stay apart from the page by being lighter
  final paper = scheme.brightness == Brightness.light ? Colors.white : null;
  return ThemeData(
    colorScheme: scheme,
    // The desktop's own interface font, instead of a Roboto that may not be installed.
    fontFamily: Platform.isLinux ? 'sans-serif' : null,
    fontFamilyFallback: _fallback,
    splashFactory: InkSparkle.splashFactory,
    // Material 3's current slider, with its handle and gapped track.
    sliderTheme: SliderThemeData(
      // The flag is deprecated only to become the default, and is the one way in.
      // ignore: deprecated_member_use
      year2023: false,
      inactiveTrackColor: scheme.secondaryContainer,
    ),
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
    bottomSheetTheme: BottomSheetThemeData(
      showDragHandle: true,
      backgroundColor: paper,
    ),
    dialogTheme: DialogThemeData(backgroundColor: paper),
    popupMenuTheme: PopupMenuThemeData(color: paper),
    menuTheme: MenuThemeData(
      style: MenuStyle(backgroundColor: WidgetStatePropertyAll(paper)),
    ),
  );
}

/// The ink on the player.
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
