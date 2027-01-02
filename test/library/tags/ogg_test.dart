import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/tags/read_tags.dart';

import '../../support/data.dart';

void main() {
  /// Puts the second half of each page of an Ogg file on a page of its own, as a program that adds tags may.
  List<int> repaged(List<int> bytes) {
    final out = <int>[];
    var at = 0;
    while (at < bytes.length) {
      final count = bytes[at + 26];
      final head = bytes.sublist(at, at + 27);
      final lacing = bytes.sublist(at + 27, at + 27 + count);
      at += 27 + count;
      final half = count ~/ 2;
      for (final part in [lacing.sublist(0, half), lacing.sublist(half)]) {
        if (part.isEmpty) continue;
        final size = part.fold(0, (a, b) => a + b);
        out.addAll([
          ...head.sublist(0, 18), 9, 9, 0, 0, 1, 2, 3, 4, part.length, //
          ...part, ...bytes.sublist(at, at + size),
        ]);
        at += size;
      }
    }
    return out;
  }

  for (final name in ['song.ogg', 'song.opus']) {
    test('$name on other pages keeps its identity', () {
      final path = alteredFixture(name, (bytes) {
        final out = repaged(bytes);
        expect(out, isNot(hasLength(bytes.length)));
        return out;
      });
      expect(readTags(path).audioId, readTags('test/fixtures/$name').audioId);
    });
  }
}
