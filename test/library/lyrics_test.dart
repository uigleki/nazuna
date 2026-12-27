import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/lyrics.dart';

void main() {
  List<(int?, String)> read(String text) => [
    for (final l in Lyrics.parse(text)!.lines) (l.time?.inMilliseconds, l.text),
  ];

  test('reads files in UTF-8, UTF-16, GBK, and Big5', () {
    expect(decodeLyrics(utf8.encode('[00:01.00]夜空')), '[00:01.00]夜空');
    final utf16 = [0xFF, 0xFE, 0x1C, 0x59, 0x7A, 0x7A];
    expect(decodeLyrics(Uint8List.fromList(utf16)), '夜空');
    final gbk = [...'[00:01.00]'.codeUnits, 0xD2, 0xB9, 0xBF, 0xD5];
    expect(decodeLyrics(Uint8List.fromList(gbk)), '[00:01.00]夜空');
    const old = '[00:01.00]故事的小黃花\n[00:05.00]從出生那年就飄著';
    expect(decodeLyrics(Uint8List.fromList(big5.encode(old))), old);
  });

  test('reads files in Shift JIS', () {
    final bytes = [
      ...'[00:01.00]'.codeUnits, 0x82, 0xB3, 0x82, 0xAD, 0x82, 0xE7, //
      0x20, 0x8D, 0xF7,
    ];
    expect(decodeLyrics(Uint8List.fromList(bytes)), '[00:01.00]さくら 桜');
  });

  test('does not take Western text for Chinese', () {
    final bytes = Uint8List.fromList('Für dich, müde Träume'.codeUnits);
    expect(decodeLyrics(bytes), 'F\uFFFDr dich, m\uFFFDde Tr\uFFFDume');
  });

  test('keeps UTF-8 with a damaged byte', () {
    final bytes = utf8.encode('第一行歌词，第二行歌词')..[4] = 0xFF;
    expect(decodeLyrics(bytes), endsWith('行歌词，第二行歌词'));
  });

  test('reads timed lines in order, with repeats and headers', () {
    expect(
      read('[ti:x]\n[00:05.5]b\r\n[00:01.25][01:00.125]a\n[00:09:50]c\n'),
      [(1250, 'a'), (5500, 'b'), (9500, 'c'), (60125, 'a')],
    );
  });

  test('applies the offset and takes word timestamps out', () {
    expect(read('[offset:+500]\n[00:01.00]<00:01.00>a <00:01.50>b'), [
      (500, 'a b'),
    ]);
  });

  test('leaves out only the line with an impossible time', () {
    const huge = '99999999999999999999:00.00';
    expect(read('[$huge]x\n[00:01.00][$huge]a\n[00:02.00]<$huge>b'), [
      (1000, 'a'),
      (2000, 'b'),
    ]);
  });

  group('times the words', () {
    List<(int, int)> marks(String text, [int line = 0]) => [
      for (final m in Lyrics.parse(text)!.lines[line].marks)
        (m.time.inMilliseconds, m.at),
    ];

    test('of enhanced LRC, up to the end it gives', () {
      expect(marks('[00:01.00]<00:01.00>夜<00:01.40>空 <00:02.00>に<00:02.50>'), [
        (1000, 0),
        (1400, 1),
        (2000, 3),
        (2500, 4),
      ]);
    });

    test('written like the times of lines', () {
      final lyrics = Lyrics.parse('[00:01.00]a[00:01.50]b[00:02.00]')!;
      expect(lyrics.lines.single.text, 'ab');
      expect(marks('[00:01.00]a[00:01.50]b[00:02.00]'), [
        (1000, 0),
        (1500, 1),
        (2000, 2),
      ]);
    });

    test('and ends the last word before the next line, or soon', () {
      const line = '[00:01.00]<00:01.00>a<00:01.50>b\n';
      expect(marks('$line[00:02.00]c').last, (1800, 2));
      expect(marks('$line[00:30.00]c').last, (2500, 2));
      expect(marks(line).last, (2500, 2));
      expect(marks('$line[00:01.60]c').last, (1500, 2));
    });

    test('again where the line repeats, and with the offset', () {
      const text =
          '[offset:+500]\n[00:01.00][00:11.00]<00:01.00>a<00:01.50>b<00:02.00>';
      expect(marks(text), [(500, 0), (1000, 1), (1500, 2)]);
      expect(marks(text, 1), [(10500, 0), (11000, 1), (11500, 2)]);
    });

    test('for whichever of the repeats they belong to', () {
      const text = '[00:11.00][00:01.00]<00:01.00>a<00:01.50>b<00:02.00>';
      expect(marks(text), [(1000, 0), (1500, 1), (2000, 2)]);
      expect(marks(text, 1), [(11000, 0), (11500, 1), (12000, 2)]);
    });

    test('not of the translation, nor of a line without any', () {
      expect(marks('[00:01.00]a<00:01.50>b<00:02.00>\n[00:01.00]night'), [
        (1000, 0),
        (1500, 1),
        (2000, 2),
      ]);
      expect(marks('[00:01.00]ab'), isEmpty);
      expect(marks('[00:01.00]<00:01.00>ab'), isEmpty);
    });

    test('that go back in time', () {
      expect(marks('[00:01.00]a<00:02.00>b<00:01.50>c<00:03.00>'), [
        (1000, 0),
        (2000, 1),
        (2000, 2),
        (3000, 3),
      ]);
    });
  });

  test('joins a line with its translation', () {
    expect(read('[00:01.00]夜\n[00:02.00]x\n[00:01.00]night'), [
      (1000, '夜\nnight'),
      (2000, 'x'),
    ]);
  });

  test('keeps plain text as it is', () {
    final lyrics = Lyrics.parse('\n[Chorus]\na  b\n\nc\n\n')!;
    expect(lyrics.timed, isFalse);
    expect(lyrics.lines.map((l) => l.text), ['[Chorus]', 'a  b', '', 'c']);
  });

  test('finds nothing in empty lyrics', () {
    expect(Lyrics.parse(null), isNull);
    expect(Lyrics.parse(' \n'), isNull);
    expect(Lyrics.parse('[00:00.00]'), isNull);
  });

  test('finds the line at a position', () {
    final lyrics = Lyrics.parse('[00:01.00]a\n[00:02.00]b')!;
    int at(int ms) => lyrics.lineAt(Duration(milliseconds: ms));
    expect([at(0), at(1000), at(1999), at(2000), at(9000)], [-1, 0, 0, 1, 1]);
  });
}
