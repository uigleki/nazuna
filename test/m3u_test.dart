import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/m3u.dart';
import 'package:nazuna/library/song.dart';

import 'support.dart';

void main() {
  Song at(String path) {
    final s = song(path);
    return Song.fromJson({...s.toJson(), 'path': path});
  }

  final a = at('/music/Rock/A/01.flac');
  final b = at('/music/Pop/B/01.flac');
  final c = at('/music/Pop/C.mp3');
  final library = [a, b, c];

  test('reads back what it writes', () {
    final read = readM3u(writeM3u([b, a, b]), library);
    expect(read.songs, [b, a, b]);
    expect(read.missing, 0);
  });

  test('finds relative entries, and those from other devices', () {
    final read = readM3u(
      '\uFEFF#EXTM3U\r\n'
      'B/01.flac\r\n'
      r'C:\Users\me\Music\Rock\A\01.flac'
      '\r\n'
      '/sdcard/Music/Pop/C.mp3\n'
      'file:///music/Pop/C.mp3\n'
      'file://localhost/music/Pop/C%2Emp3\n'
      'file:///music/Pop/%E0%A4%A.mp3\n'
      'gone.flac\n'
      'D/01.flac\n'
      '/elsewhere/E/01.flac\n',
      library,
      folder: '/music/Pop',
    );
    expect(read.songs, [b, a, c, c, c]);
    expect(read.missing, 4);
  });

  test('reads files in UTF-8, UTF-16, and Windows code pages', () {
    const text = '/music/Beyoncé/Halo – Live.mp3';
    expect(decodeM3u(utf8.encode(text)), text);
    expect(decodeM3u([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]), text);
    expect(
      decodeM3u([
        0xFF,
        0xFE,
        for (final c in text.codeUnits) ...[c & 0xFF, c >> 8],
      ]),
      text,
    );
    expect(
      decodeM3u([
        0xFE,
        0xFF,
        for (final c in text.codeUnits) ...[c >> 8, c & 0xFF],
      ]),
      text,
    );
    expect(
      decodeM3u([
        ...'/music/Beyonc'.codeUnits,
        0xE9,
        ...'/Halo '.codeUnits,
        0x96,
        ...' Live.mp3'.codeUnits,
      ]),
      text,
    );
  });
}
