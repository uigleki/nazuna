import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/colors.dart';

void main() {
  /// The seed of a cover with [colors], each for its number of pixels.
  Future<Color> seed(Map<Color, int> colors) async => Color(
    await seedOf(
      ByteData.sublistView(
        Uint8List.fromList([
          for (final MapEntry(key: color, value: pixels) in colors.entries)
            for (var i = 0; i < pixels; i++)
              for (final part in [color.r, color.g, color.b, color.a])
                (part * 255).round(),
        ]),
      ),
    ),
  );

  test('a cover seeds the colors with its own, and not with white', () async {
    const teal = Color(0xFF009688);
    expect(await seed({Colors.white: 300, teal: 200}), teal);
  });

  test('a cover in gray leaves the app in gray', () async {
    final gray = await seed({
      for (var i = 0; i < 256; i++) Color.fromARGB(255, i, i, i): 1,
    });
    final colors = CoverColors.found(gray.toARGB32());
    for (final brightness in Brightness.values) {
      final scheme = colors.scheme(brightness);
      expect(scheme.primary, neutralScheme(brightness).primary);
      expect(HSLColor.fromColor(scheme.secondaryContainer).saturation, 0);
    }
  });

  for (final brightness in Brightness.values) {
    test('a cover colors only what stands out in the ${brightness.name}', () {
      final cover = CoverColors(Colors.red).scheme(brightness);
      final neutral = neutralScheme(brightness);
      expect(cover.primary, isNot(neutral.primary));
      expect(
        cover,
        neutral.copyWith(
          primary: cover.primary,
          primaryContainer: cover.primaryContainer,
          secondaryContainer: cover.secondaryContainer,
          inversePrimary: cover.inversePrimary,
        ),
      );
    });
  }
}
