import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/store.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/platform/floating_lyrics.dart';

import 'support.dart';

void main() {
  test('the floating lyrics settings survive a restart', () async {
    final dir = Directory.systemTemp.createTempSync('nazuna');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = JsonFile('${dir.path}/settings.json');
    final settings = Settings(file)
      ..floatingLyrics = true
      ..floatingLocked = true
      ..floatingPosition = (1, 0.25)
      ..floatingSize = 26
      ..floatingColor = floatingLyricsColors[2];
    await file.settled;
    final again = Settings(JsonFile(file.path));
    await again.load();
    expect(again.floatingLyrics, isTrue);
    expect(again.floatingLocked, isTrue);
    expect(again.floatingPosition, (1.0, 0.25));
    expect(again.floatingSize, 26);
    expect(again.floatingColor, floatingLyricsColors[2]);
  });

  test('the window gets timed lines, or else the song', () {
    expect(floatingLyricsMessage(null, null), isNull);
    final timed = Lyrics.parse('[00:01.00]a\n[00:01.00]A\n[00:02.50]b');
    expect(floatingLyricsMessage(song('x'), timed)!['lines'], [
      [1000, 'a\nA'],
      [2500, 'b'],
    ]);
    final untimed = floatingLyricsMessage(song('x'), Lyrics.parse('a\nb'))!;
    expect(untimed['lines'], isEmpty);
    expect(untimed['title'], 'x');
  });
}
