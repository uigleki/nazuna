import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/lyrics.dart';

void main() {
  List<(int?, String)> read(String text) => [
    for (final l in Lyrics.parse(text)!.lines) (l.time?.inMilliseconds, l.text),
  ];

  test('reads timed lines in order, with repeats and headers', () {
    expect(
      read('[ti:x]\n[00:05.5]b\r\n[00:01.25][01:00.125]a\n[00:09:50]c\n'),
      [(1250, 'a'), (5500, 'b'), (9500, 'c'), (60125, 'a')],
    );
  });

  test('applies the offset and drops word timestamps', () {
    expect(read('[offset:+500]\n[00:01.00]<00:01.00>a <00:01.50>b'), [
      (500, 'a b'),
    ]);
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
