import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/covers.dart';
import 'package:nazuna/ui/theme.dart';

void main() {
  test('a cover seeds the theme with its own color', () async {
    const teal = Color(0xFF009688);
    final pixels = ByteData.sublistView(
      Uint8List.fromList([
        for (var i = 0; i < 300; i++) ...[255, 255, 255, 255],
        for (var i = 0; i < 200; i++) ...[0x00, 0x96, 0x88, 255],
      ]),
    );
    expect(Color(await seedOf(pixels)), teal);
  });

  test('a cover without color takes the color of the app', () async {
    final pixels = ByteData.sublistView(
      Uint8List.fromList([
        for (var i = 0; i < 256; i++) ...[i, i, i, 255],
      ]),
    );
    expect(await seedOf(pixels), themeSeed.toARGB32());
  });

  test('a cover colors only what stands out', () {
    for (final brightness in Brightness.values) {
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
    }
  });
}
