import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/covers.dart';

ByteData _pixels(List<(int count, Color color)> parts) => ByteData.sublistView(
  Uint8List.fromList([
    for (final (count, color) in parts)
      for (var i = 0; i < count; i++) ...[
        (color.r * 255).round(),
        (color.g * 255).round(),
        (color.b * 255).round(),
        255,
      ],
  ]),
);

void main() {
  test('a cover seeds the theme with its own color', () async {
    const teal = Color(0xFF009688);
    expect(await seedOf(_pixels([(300, Colors.white), (200, teal)])), teal);
  });

  test('a cover without color seeds nothing', () async {
    expect(
      await seedOf(
        _pixels([
          (300, Colors.white),
          (200, Colors.black),
          (100, const Color(0xFF808080)),
        ]),
      ),
      isNull,
    );
  });
}
