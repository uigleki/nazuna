import 'dart:convert';

import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:nazuna/library/tags/read_tags.dart';
import 'package:nazuna/library/tags/tags.dart';

import '../../support/data.dart';

/// By the number a frame header gives.
const _kbps = {1: 32, 9: 128, 10: 160, 11: 192};

List<int> _int32(int v) => [for (var i = 0; i < 4; i++) v >> 8 * i & 255];

List<int> _item(String key, List<int> value, {int flags = 0}) => [
  ..._int32(value.length), ..._int32(flags), ...key.codeUnits, 0, ...value, //
];

/// The header or the footer of an APE tag with [items], as [flag] says.
List<int> _edge(int flag, List<int> items) => [
  ...'APETAGEX'.codeUnits, ..._int32(2000), ..._int32(items.length + 32), //
  ..._int32(1), 0, 0, 0, flag, ...List.filled(8, 0),
];

/// An APE tag as players of old ones write it, with its footer alone.
List<int> _ape(List<int> items) => [...items, ..._edge(0, items)];

void main() {
  group('the length of an MP3 file without a header', () {
    Duration length(int Function(int frame) bitrate) => readTags(
      alteredFixture(
        'song.mp3',
        (_) => [
          for (var i = 0; i < 400; i++) ...[
            0xFF, 0xFB, bitrate(i) << 4, 0x00, //
            ...List.filled(144000 * _kbps[bitrate(i)]! ~/ 44100 - 4, 0),
          ],
        ],
      ),
    ).duration;
    const expected = 400 * 1152 / 44.1;

    test('comes from its frames where the bitrate varies', () {
      // Quiet at the start, as songs often are
      final varied = length((i) => i < 40 ? 1 : 9 + i % 3);
      expect(varied.inMilliseconds, closeTo(expected, 30));
    });

    test('comes from its size where the bitrate stays', () {
      expect(length((_) => 9).inMilliseconds, closeTo(expected, 100));
    });
  });

  group('the APE tag of an MP3 file', () {
    final items = [
      ..._item('REPLAYGAIN_TRACK_GAIN', '-6.500000 dB'.codeUnits),
      ..._item('Cover Art (Front)', [1, 2, 3], flags: 2),
      ..._item('Artist', utf8.encode('Alice\u0000Bob')),
      ..._item('Title', 'Ape'.codeUnits),
      ..._item('Year', '1999'.codeUnits),
    ];
    final id3v1 = [...'TAGCut'.codeUnits, ...List.filled(122, 0)];

    /// Reads a file without other tags that has [behind] its audio.
    Tags read(List<int> behind) => readTags(
      alteredFixture(
        'song.mp3',
        (_) => [0xFF, 0xFB, 0x90, 0x00, ...List.filled(1000, 0), ...behind],
      ),
    );

    /// Reads a file with ID3v2 tags that has [behind] its audio.
    Tags readTagged(List<int> behind) =>
        readTags(alteredFixture('song.mp3', (bytes) => [...bytes, ...behind]));

    for (final (what, behind) in [
      (
        'with a header',
        [..._edge(0xA0, items), ...items, ..._edge(0x80, items)],
      ),
      ('without one', _ape(items)),
      ('before an ID3v1 tag', [..._ape(items), ...id3v1]),
    ]) {
      test('is read $what', () {
        final tags = read(behind);
        expect(tags.loudness.trackGain, -6.5);
        expect(tags.all('ARTIST'), ['Alice', 'Bob']);
        expect(tags.first('TITLE'), 'Ape');
        expect(tags.first('DATE'), '1999');
      });

      test('leaves the audio its identity $what', () {
        expect(read(behind).audioId, read(const []).audioId);
      });
    }

    test('gives way to what ID3v2 says', () {
      final tags = readTagged(_ape(items));
      expect(tags.first('TITLE'), '夜明けの歌');
      expect(tags.loudness.trackGain, isNot(-6.5));
    });

    test('names no other artists beside those of ID3v2', () {
      final old = _ape(_item('Artists', 'Old'.codeUnits));
      expect(read(old).first('ARTISTS'), 'Old');
      expect(readTagged(old).all('ARTISTS'), isNot(contains('Old')));
    });

    test('holds nothing when it claims to be larger than the file', () {
      expect(read(_edge(0, items)).fields, isEmpty);
    });
  });
}
