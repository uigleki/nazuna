import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/platform/floating_lyrics.dart';

import 'support.dart';

void main() {
  test('the floating lyrics settings survive a restart', () async {
    final settings = Settings()
      ..floatingLyrics = true
      ..floatingLocked = true
      ..floatingPosition = (1, 0.25)
      ..floatingSize = 26
      ..floatingColor = 0xFFFFE082;
    await settings.settled;
    final again = Settings();
    await again.load();
    expect(again.floatingLyrics, isTrue);
    expect(again.floatingLocked, isTrue);
    expect(again.floatingPosition, (1.0, 0.25));
    expect(again.floatingSize, 26);
    expect(again.floatingColor, 0xFFFFE082);
    again.floatingColor = null;
    await again.settled;
    final following = Settings();
    await following.load();
    expect(following.floatingColor, isNull);
  });

  test('the window gets timed lines, or else the song', () {
    expect(floatingLyricsMessage(null, null), isNull);
    final timed = Lyrics.parse('[00:01.00]a\n[00:01.00]A\n[00:02.50]b');
    expect(floatingLyricsMessage(song('x'), timed)!['lines'], [
      [1000, 'a\nA'],
      [2500, 'b'],
    ]);
    final words = Lyrics.parse('[00:01.00]a<00:01.50>b<00:02.00>');
    expect(floatingLyricsMessage(song('x'), words)!['lines'], [
      [1000, 'ab', 1000, 0, 1500, 1, 2000, 2],
    ]);
    final untimed = floatingLyricsMessage(song('x'), Lyrics.parse('a\nb'))!;
    expect(untimed['lines'], isEmpty);
    expect(untimed['title'], 'x');
  });
}
