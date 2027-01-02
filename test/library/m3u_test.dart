import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:enough_convert/gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/m3u.dart';
import 'package:nazuna/model/song.dart';
import 'package:path/path.dart' as p;

import '../support/songs.dart';

Song _at(String path) => song(path, path: path);

void main() {
  group('a playlist', () {
    final a = _at('/music/Rock/A/01.flac');
    final b = _at('/music/Pop/B/01.flac');
    final c = _at('/music/Pop/C.mp3');
    final library = [a, b, c];

    ({List<Song> songs, int missing}) read(String text) =>
        readM3u(text, library, folder: '/music/Pop', paths: p.posix);

    test('comes back as it was written', () {
      final back = readM3u(writeM3u([b, a, b]), library, paths: p.posix);
      expect(back.songs, [b, a, b]);
      expect(back.missing, 0);
    });

    test('may have comments, a mark of its encoding, and any line ends', () {
      final back = read('\uFEFF#EXTM3U\r\nB/01.flac\r\n\nC.mp3\n');
      expect(back.songs, [b, c]);
      expect(back.missing, 0);
    });

    for (final (entry, found) in [
      ('B/01.flac', b),
      (r'C:\Users\me\Music\Rock\A\01.flac', a),
      ('/sdcard/Music/Pop/C.mp3', c),
      ('file:///music/Pop/C.mp3', c),
      ('file://localhost/music/Pop/C%2Emp3', c),
    ]) {
      test('finds $entry', () => expect(read(entry).songs, [found]));
    }

    for (final entry in [
      'gone.flac',
      'D/01.flac',
      '/elsewhere/E/01.flac',
      'file:///music/Pop/%E0%A4%A.mp3',
    ]) {
      test('counts $entry as missing', () {
        final back = read(entry);
        expect(back.songs, isEmpty);
        expect(back.missing, 1);
      });
    }
  });

  group('a playlist on Windows', () {
    final a = _at(r'D:\Music\Rock\A\01.flac');
    final b = _at(r'D:\Music\Pop\B\01.flac');
    final c = _at(r'\\nas\Music\Pop\C.mp3');
    final d = _at(r'D:\Music\Pop\100% é.mp3');
    final library = [a, b, c, d];

    ({List<Song> songs, int missing}) read(String text) =>
        readM3u(text, library, folder: r'D:\Music\Pop', paths: p.windows);

    test('comes back as it was written', () {
      expect(read(writeM3u([c, a, d, b])).songs, [c, a, d, b]);
    });

    for (final (entry, found) in [
      (r'd:\music\ROCK\a\01.FLAC', a),
      ('D:/Music/Rock/A/01.flac', a),
      (r'..\Rock\A\01.flac', a),
      ('../rock/./A/01.flac', a),
      (r'\Music\Rock\A\01.flac', a),
      ('file:///D:/Music/Rock/A/01.flac', a),
      ('file:///d:/Music/Rock/A/01.flac', a),
      (r'B\01.flac', b),
      ('/home/me/Music/Pop/B/01.flac', b),
      (r'\\NAS\music\pop\c.mp3', c),
      ('//nas/Music/Pop/C.mp3', c),
      ('file://nas/Music/Pop/C.mp3', c),
      ('file:////nas/Music/Pop/C.mp3', c),
      ('file:///D:/Music/Pop/100%25%20%C3%A9.mp3', d),
    ]) {
      test('finds $entry', () => expect(read(entry).songs, [found]));
    }

    test('counts one on another drive as missing', () {
      expect(read(r'E:\Other\D\01.flac').missing, 1);
    });
  });

  group('a playlist file is read in', () {
    List<int> utf16(String text, Endian endian) {
      final data = ByteData(2 + 2 * text.length)..setUint16(0, 0xFEFF, endian);
      for (final (i, unit) in text.codeUnits.indexed) {
        data.setUint16(2 + 2 * i, unit, endian);
      }
      return data.buffer.asUint8List();
    }

    const text = '/music/Beyoncé/Halo – Live.mp3';
    const traditional = 'D:\\音樂\\周杰倫\\七里香.mp3';
    const simplified = 'D:\\音乐\\周杰伦\\晴天.mp3';
    for (final (encoding, bytes, expected) in [
      ('UTF-8', utf8.encode(text), text),
      ('UTF-8 with a mark', [0xEF, 0xBB, 0xBF, ...utf8.encode(text)], text),
      ('UTF-16, little end first', utf16(text, Endian.little), text),
      ('UTF-16, big end first', utf16(text, Endian.big), text),
      (
        'Windows-1252',
        [
          ...'/music/Beyonc'.codeUnits, 0xE9, ...'/Halo '.codeUnits, 0x96, //
          ...' Live.mp3'.codeUnits,
        ],
        text,
      ),
      ('GBK', gbk.encode(simplified), simplified),
      ('Big5', big5.encode(traditional), traditional),
      (
        'Shift JIS',
        [
          ...'D:\\'.codeUnits, 0x89, 0xB9, 0x8A, 0x79, ...'\\'.codeUnits, //
          0x89, 0x8A, ...'.mp3'.codeUnits,
        ],
        'D:\\音楽\\炎.mp3',
      ),
    ]) {
      test(encoding, () {
        expect(decodeM3u(Uint8List.fromList(bytes)), expected);
      });
    }
  });
}
