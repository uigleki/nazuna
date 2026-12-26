import 'package:flutter/foundation.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    show QuantizerCelebi, Score;
import 'package:material_ui/material_ui.dart';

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
/// `Accent` gives the controls in it those of the cover.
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

/// The app's colors from one cover.
class CoverColors {
  CoverColors(this.seed)
    : light = _from(seed, Brightness.light),
      dark = _from(seed, Brightness.dark);

  /// The neutral colors, with those of the cover for what is to stand out.
  static ColorScheme _from(Color seed, Brightness brightness) {
    final cover = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    return neutralScheme(brightness).copyWith(
      primary: cover.primary,
      primaryContainer: cover.primaryContainer,
      secondaryContainer: cover.secondaryContainer,
      inversePrimary: cover.inversePrimary,
    );
  }

  final Color seed;
  final ColorScheme light;
  final ColorScheme dark;

  ColorScheme scheme(Brightness brightness) =>
      brightness == Brightness.light ? light : dark;

  /// For the floating lyrics, which are over anything, and so always light with a dark edge.
  Color get floating => dark.primary;
}

/// The color [ColorScheme.fromImageProvider] would seed its scheme with, from an RGBA image.
/// That one does this work on the UI thread, which it blocks for many frames.
Future<int> seedOf(ByteData pixels) async {
  final colors = await QuantizerCelebi().quantize([
    for (var i = 0; i + 3 < pixels.lengthInBytes; i += 4)
      0xFF000000 | pixels.getUint32(i) >> 8,
  ], 128);
  return Score.score(
    colors.colorToCount,
    desired: 1,
    fallbackColorARGB: themeSeed.toARGB32(),
  ).first;
}
