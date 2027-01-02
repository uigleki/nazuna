import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/lyrics.dart';

void main() {
  /// The time of each line in milliseconds, and its text.
  List<(int?, String)> lines(String text) => [
    for (final l in Lyrics.parse(text)!.lines) (l.time?.inMilliseconds, l.text),
  ];

  /// When each word of the line at [index] starts in milliseconds, and where in the text.
  List<(int, int)> words(String text, [int index = 0]) => [
    for (final m in Lyrics.parse(text)!.lines[index].marks)
      (m.time.inMilliseconds, m.at),
  ];

  group('a lyrics file is read in', () {
    const traditional = '[00:01.00]故事的小黃花\n[00:05.00]從出生那年就飄著';
    for (final (encoding, bytes, expected) in [
      ('UTF-8', utf8.encode('[00:01.00]夜空'), '[00:01.00]夜空'),
      ('UTF-16', [0xFF, 0xFE, 0x1C, 0x59, 0x7A, 0x7A], '夜空'),
      (
        'GBK',
        [...'[00:01.00]'.codeUnits, 0xD2, 0xB9, 0xBF, 0xD5],
        '[00:01.00]夜空',
      ),
      ('Big5', big5.encode(traditional), traditional),
      (
        'Shift JIS',
        [
          ...'[00:01.00]'.codeUnits, 0x82, 0xB3, 0x82, 0xAD, 0x82, 0xE7, //
          0x20, 0x8D, 0xF7,
        ],
        '[00:01.00]さくら 桜',
      ),
      (
        'UTF-8 in spite of a damaged byte',
        utf8.encode('第一行歌词')..[4] = 0xFF,
        '第\uFFFD\uFFFD\uFFFD行歌词',
      ),
      (
        'UTF-8 rather than as Chinese, where Western letters are damaged',
        'Für dich, müde Träume'.codeUnits,
        'F\uFFFDr dich, m\uFFFDde Tr\uFFFDume',
      ),
    ]) {
      test(encoding, () {
        expect(decodeLyrics(Uint8List.fromList(bytes)), expected);
      });
    }
  });

  group('timed lines', () {
    test('come in order, each as often as it has times', () {
      expect(lines('[00:05.5]b\r\n[00:01.25][01:00.125]a\n[00:09:50]c\n'), [
        (1250, 'a'),
        (5500, 'b'),
        (9500, 'c'),
        (60125, 'a'),
      ]);
    });

    test('leave out headers', () {
      expect(lines('[ti:x]\n[00:01.00]a'), [(1000, 'a')]);
    });

    test('come earlier by the offset', () {
      expect(lines('[offset:+500]\n[00:01.00]a'), [(500, 'a')]);
    });

    test('with an impossible time are left out alone', () {
      const huge = '99999999999999999999:00.00';
      expect(lines('[$huge]x\n[00:01.00][$huge]a\n[00:02.00]<$huge>b'), [
        (1000, 'a'),
        (2000, 'b'),
      ]);
    });

    test('at the same time are a line with its translation', () {
      expect(lines('[00:01.00]夜\n[00:02.00]x\n[00:01.00]night'), [
        (1000, '夜\nnight'),
        (2000, 'x'),
      ]);
    });
  });

  group('timed words', () {
    test('start where enhanced LRC says, up to the end it gives', () {
      const text = '[00:01.00]<00:01.00>夜<00:01.40>空 <00:02.00>に<00:02.50>';
      expect(lines(text), [(1000, '夜空 に')]);
      expect(words(text), [(1000, 0), (1400, 1), (2000, 3), (2500, 4)]);
    });

    test('may be written like the times of lines', () {
      const text = '[00:01.00]a[00:01.50]b[00:02.00]';
      expect(lines(text), [(1000, 'ab')]);
      expect(words(text), [(1000, 0), (1500, 1), (2000, 2)]);
    });

    for (final (what, next, end) in const [
      ('the next line', '[00:02.00]c', 1800),
      ('a while, before a later line', '[00:30.00]c', 2500),
      ('a while, in the last line', '', 2500),
      (
        'the word starts, when the next line follows at once',
        '[00:01.60]c',
        1500,
      ),
    ]) {
      test('without an end last until $what', () {
        expect(words('[00:01.00]<00:01.00>a<00:01.50>b\n$next').last, (end, 2));
      });
    }

    test('come earlier by the offset', () {
      expect(words('[offset:+500]\n[00:01.00]a<00:01.50>b<00:02.00>'), [
        (500, 0),
        (1000, 1),
        (1500, 2),
      ]);
    });

    for (final times in ['[00:01.00][00:11.00]', '[00:11.00][00:01.00]']) {
      test('repeat with their line, as after $times', () {
        final text = '$times<00:01.00>a<00:01.50>b<00:02.00>';
        expect(words(text), [(1000, 0), (1500, 1), (2000, 2)]);
        expect(words(text, 1), [(11000, 0), (11500, 1), (12000, 2)]);
      });
    }

    test('are not those of the translation', () {
      const text = '[00:01.00]a<00:01.50>b<00:02.00>\n[00:01.00]night';
      expect(words(text), [(1000, 0), (1500, 1), (2000, 2)]);
    });

    for (final text in ['[00:01.00]ab', '[00:01.00]<00:01.00>ab']) {
      test('are none in $text', () => expect(words(text), isEmpty));
    }

    test('never go back in time', () {
      expect(words('[00:01.00]a<00:02.00>b<00:01.50>c<00:03.00>'), [
        (1000, 0),
        (2000, 1),
        (2000, 2),
        (3000, 3),
      ]);
    });
  });

  test('plain text stays as it is, without empty lines around it', () {
    final lyrics = Lyrics.parse('\n[Chorus]\na  b\n\nc\n\n')!;
    expect(lyrics.timed, isFalse);
    expect(lyrics.lines.map((l) => l.text), ['[Chorus]', 'a  b', '', 'c']);
  });

  for (final text in [null, ' \n', '[00:00.00]']) {
    test('there are no lyrics in ${jsonEncode(text)}', () {
      expect(Lyrics.parse(text), isNull);
    });
  }

  for (final (time, line) in const [
    (0, -1),
    (1000, 0),
    (1999, 0),
    (2000, 1),
    (9000, 1),
  ]) {
    test('at $time ms, the line sung is number $line', () {
      final lyrics = Lyrics.parse('[00:01.00]a\n[00:02.00]b')!;
      expect(lyrics.lineAt(Duration(milliseconds: time)), line);
    });
  }
}
