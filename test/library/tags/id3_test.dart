import 'dart:convert';

import 'package:enough_convert/big5.dart';
import 'package:enough_convert/gbk.dart';
import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:nazuna/library/tags/read_tags.dart';
import 'package:nazuna/library/tags/tags.dart';

import '../../support/data.dart';

/// A frame of an ID3v2 tag with [text] in the encoding of that number.
List<int> _frame(String id, List<int> text, {required int encoding}) => [
  ...id.codeUnits, 0, 0, 0, text.length + 1, 0, 0, encoding, ...text, //
];

/// An ID3v2 tag with [frames].
List<int> _tag(List<int> frames, {required int version}) => [
  ...'ID3'.codeUnits, version, 0, 0, 0, 0, //
  frames.length >> 7, frames.length & 127, ...frames,
];

/// An MP3 file with [texts] in frames that say they are Latin-1, or with [behind] in ID3v1.
Tags _read(Map<String, List<int>> texts, {List<List<int>>? behind}) => readTags(
  withPicture: true,
  alteredFixture(
    'song.mp3',
    (_) => [
      ..._tag(version: 3, [
        for (final MapEntry(key: id, value: text) in texts.entries)
          ..._frame(id, text, encoding: 0),
      ]),
      0xFF, 0xFB, 0x90, 0x00, ...List.filled(1000, 0), //
      if (behind != null) ...[
        ...'TAG'.codeUnits,
        for (final text in behind) ...[...text, ...List.filled(30, 0)].take(30),
        ...List.filled(125 - 30 * behind.length, 0),
      ],
    ],
  ),
);

void main() {
  test('a tag in front of a FLAC file only adds what that lacks', () {
    final path = alteredFixture(
      'song.flac',
      (bytes) => [
        ..._tag(version: 4, [
          ..._frame('TPE1', 'Other'.codeUnits, encoding: 3),
          ..._frame('TSOP', 'Sorted'.codeUnits, encoding: 3),
        ]),
        ...bytes,
      ],
    );
    final tags = readTags(path);
    final plain = readTags('test/fixtures/song.flac');
    expect(tags.all('ARTIST'), plain.all('ARTIST'));
    expect(tags.first('ARTISTSORT'), 'Sorted');
    expect(tags.audioId, plain.audioId);
  });

  for (final (text, names) in const [
    ('17', ['Rock']),
    ('(17)Rock', ['Rock']),
    ('(4)Eurodisco', ['Disco', 'Eurodisco']),
    ('(51)(39)', ['Techno-Industrial', 'Noise']),
    ('(191)', ['Psybient']),
    ('(999)', ['(999)']),
    ('(Neo) Soul', ['(Neo) Soul']),
  ]) {
    test('the genre $text is $names', () {
      expect(_read({'TCON': text.codeUnits}).list('GENRE'), names);
    });
  }

  group('text that only claims to be Latin-1', () {
    void expectRead(
      List<int> Function(String) encode, {
      required String title,
      required String artist,
      required String album,
    }) {
      final tags = _read({
        'TIT2': encode(title),
        'TPE1': encode(artist),
        'TALB': encode(album),
      });
      expect(tags.first('TITLE'), title);
      expect(tags.first('ARTIST'), artist);
      expect(tags.first('ALBUM'), album);
    }

    test('is read in GBK', () {
      expectRead(gbk.encode, title: '晴天', artist: '周杰伦', album: '叶惠美');
    });

    test('is read in Big5', () {
      expectRead(big5.encode, title: '愛在西元前', artist: '周杰倫', album: '范特西');
    });

    test('is read in UTF-8', () {
      final tags = _read({'TIT2': utf8.encode('晴天 Björk')});
      expect(tags.first('TITLE'), '晴天 Björk');
    });

    for (final (text, bytes) in const [
      ('夜に駆ける', [0x96, 0xE9, 0x82, 0xC9, 0x8B, 0xEC, 0x82, 0xAF, 0x82, 0xE9]),
      ('米津玄師', [0x95, 0xC4, 0x92, 0xC3, 0x8C, 0xBA, 0x8E, 0x74]),
      ('スター', [0x83, 0x58, 0x83, 0x5E, 0x81, 0x5B]),
      ('恋', [0x97, 0xF6]),
    ]) {
      test('is read in Shift JIS, as $text', () {
        expect(_read({'TIT2': bytes}).first('TITLE'), text);
      });
    }

    for (final text in ['君の知らない物語', 'さよなら', '残酷な天使のテーゼ']) {
      test('is read in GBK for a Japanese song, as $text', () {
        expect(_read({'TIT2': gbk.encode(text)}).first('TITLE'), text);
      });
    }

    test('is read in two encodings after two programs wrote it', () {
      final tags = _read({
        'TIT2': gbk.encode('月亮代表我的心'),
        'TPE1': utf8.encode('邓丽君'),
      });
      expect(tags.first('TITLE'), '月亮代表我的心');
      expect(tags.first('ARTIST'), '邓丽君');
    });

    for (final text in [
      'Björk', 'Sigur Rós', 'Ágætis byrjun', 'Motörhead', 'Für Elise', //
      'Édith Piaf', 'Los Ángeles Azules', 'Mötley Crüe', 'Åse', 'Ænima',
      'CORAÇÃO', 'CANÇÕES DE AMOR', 'MAÇÃ', 'GRÖßE',
    ]) {
      test('stays Western where it is, as $text', () {
        expect(_read({'TIT2': latin1.encode(text)}).first('TITLE'), text);
      });
    }

    for (final bytes in [
      [...'Don'.codeUnits, 0x92, ...'t Stop'.codeUnits],
      [0x93, ...'Heroes'.codeUnits, 0x94],
      [...'l'.codeUnits, 0x92, 0xE9, ...'t'.codeUnits, 0xE9],
      [0x93, 0xC0, ...' la carte'.codeUnits, 0x94],
    ]) {
      final text = latin1.decode(bytes);
      test('with quotes of Windows is not Japanese, in $text', () {
        expect(_read({'TIT2': bytes}).first('TITLE'), text);
      });
    }

    test('of a picture leaves the rest as it is', () {
      final tags = _read({
        'TIT2': 'Plain'.codeUnits,
        'APIC': [...'image/png'.codeUnits, 0, 3, 0xE9, 0, 1, 2, 3],
      });
      expect(tags.first('TITLE'), 'Plain');
      expect(tags.picture, [1, 2, 3]);
    });

    test('is read in ID3v1 too, even cut within a character', () {
      final tags = _read(
        const {},
        behind: [gbk.encode('a${'我' * 20}'), gbk.encode('五月天')],
      );
      expect(tags.first('TITLE'), 'a${'我' * 14}');
      expect(tags.first('ARTIST'), '五月天');
    });
  });
}
