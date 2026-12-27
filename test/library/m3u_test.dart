import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:enough_convert/gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/m3u.dart';
import 'package:nazuna/model/song.dart';
import 'package:path/path.dart' as p;

import '../support.dart';

void main() {
  Song at(String path) => song(path, path: path);

  final a = at('/music/Rock/A/01.flac');
  final b = at('/music/Pop/B/01.flac');
  final c = at('/music/Pop/C.mp3');
  final library = [a, b, c];

  test('reads back what it writes', () {
    final read = readM3u(writeM3u([b, a, b]), library, paths: p.posix);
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
      paths: p.posix,
    );
    expect(read.songs, [b, a, c, c, c]);
    expect(read.missing, 4);
  });

  test('reads the paths of Windows however they are written', () {
    final a = at(r'D:\Music\Rock\A\01.flac');
    final b = at(r'D:\Music\Pop\B\01.flac');
    final c = at(r'\\nas\Music\Pop\C.mp3');
    final d = at(r'D:\Music\Pop\100% é.mp3');
    final library = [a, b, c, d];
    final back = readM3u(writeM3u([c, a, d, b]), library, paths: p.windows);
    expect(back.songs, [c, a, d, b]);
    const entries = {
      r'd:\music\ROCK\a\01.FLAC': 0,
      'D:/Music/Rock/A/01.flac': 0,
      r'..\Rock\A\01.flac': 0,
      '../rock/./A/01.flac': 0,
      r'\Music\Rock\A\01.flac': 0,
      'file:///D:/Music/Rock/A/01.flac': 0,
      'file:///d:/Music/Rock/A/01.flac': 0,
      r'B\01.flac': 1,
      '/home/me/Music/Pop/B/01.flac': 1,
      r'\\NAS\music\pop\c.mp3': 2,
      '//nas/Music/Pop/C.mp3': 2,
      'file://nas/Music/Pop/C.mp3': 2,
      'file:////nas/Music/Pop/C.mp3': 2,
      'file:///D:/Music/Pop/100%25%20%C3%A9.mp3': 3,
    };
    for (final MapEntry(key: entry, value: i) in entries.entries) {
      final read = readM3u(
        entry,
        library,
        folder: r'D:\Music\Pop',
        paths: p.windows,
      );
      expect(read.songs, [library[i]], reason: entry);
    }
    final gone = readM3u(r'E:\Other\D\01.flac', library, paths: p.windows);
    expect(gone.missing, 1);
  });

  test('reads files in Shift JIS', () {
    final bytes = [
      ...'D:\\'.codeUnits, 0x89, 0xB9, 0x8A, 0x79, ...'\\'.codeUnits, //
      0x89, 0x8A, ...'.mp3'.codeUnits,
    ];
    expect(decodeM3u(Uint8List.fromList(bytes)), 'D:\\音楽\\炎.mp3');
  });

  test('reads files in GBK and Big5', () {
    const text = 'D:\\音樂\\周杰倫\\七里香.mp3';
    expect(decodeM3u(Uint8List.fromList(big5.encode(text))), text);
    const simplified = 'D:\\音乐\\周杰伦\\晴天.mp3';
    expect(decodeM3u(Uint8List.fromList(gbk.encode(simplified))), simplified);
  });

  test('reads files in UTF-8, UTF-16, and Windows code pages', () {
    const text = '/music/Beyoncé/Halo – Live.mp3';
    expect(decodeM3u(utf8.encode(text)), text);
    expect(
      decodeM3u(Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)])),
      text,
    );
    expect(
      decodeM3u(
        Uint8List.fromList([
          0xFF,
          0xFE,
          for (final c in text.codeUnits) ...[c & 0xFF, c >> 8],
        ]),
      ),
      text,
    );
    expect(
      decodeM3u(
        Uint8List.fromList([
          0xFE,
          0xFF,
          for (final c in text.codeUnits) ...[c >> 8, c & 0xFF],
        ]),
      ),
      text,
    );
    expect(
      decodeM3u(
        Uint8List.fromList([
          ...'/music/Beyonc'.codeUnits,
          0xE9,
          ...'/Halo '.codeUnits,
          0x96,
          ...' Live.mp3'.codeUnits,
        ]),
      ),
      text,
    );
  });
}
