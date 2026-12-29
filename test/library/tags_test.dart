import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:enough_convert/big5.dart';
import 'package:enough_convert/gbk.dart';
import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:nazuna/library/tagged_song.dart';
import 'package:nazuna/library/tags/read_tags.dart';
import 'package:nazuna/library/tags/tags.dart';
import 'package:nazuna/model/loudness.dart';
import 'package:nazuna/model/song.dart';

import '../support.dart';

Song song(String name) {
  final path = 'test/fixtures/$name';
  return songFromTags(
    tags: readTags(path, withPicture: true),
    path: path,
    size: 0,
    modified: DateTime.utc(2026),
  );
}

/// By the number a frame header gives.
const _kbps = {1: 32, 9: 128, 10: 160, 11: 192};

void main() {
  final cover = File('test/fixtures/cover.png').readAsBytesSync();

  for (final name in [
    'song.flac',
    'song.mp3',
    'song-v23.mp3',
    'aac.m4a',
    'alac.m4a',
    'song.opus',
    'song.ogg',
  ]) {
    test('reads every tag of $name', () {
      final s = song(name);
      expect(s.title, '夜明けの歌');
      expect(s.artist, '甲 feat. 乙');
      expect(s.artists, ['甲', '乙']);
      expect(s.album, 'Album');
      expect(s.genres, ['J-pop', 'Anison']);
      expect(s.languages, ['jpn', 'eng']);
      expect(s.track, 3);
      expect(
        s.loudness.factor(const ReplayGain(mode: ReplayGainMode.track)),
        closeTo(0.5, 0.001),
      );
      expect(s.duration.inMilliseconds, closeTo(500, 80));
      final tags = readTags('test/fixtures/$name', withPicture: true);
      expect(readPicture('test/fixtures/$name', tags.pictureId!), tags.picture);
      expect(readPicture('test/fixtures/$name', 'another'), isNull);
      expect(tags.first('LYRICS'), '[00:01.00]line');
      expect(tags.picture, cover);
    });
  }

  test('reads RIFF info and lengths of untagged files', () {
    expect(song('song.wav').title, 'Wave');
    expect(song('song.wav').artist, 'Someone');
    expect(song('song.wav').duration.inMilliseconds, closeTo(500, 5));
    expect(song('song.aac').title, 'song');
    expect(song('song.aac').duration.inMilliseconds, closeTo(500, 80));
  });

  test('treats ARTIST as one name without ARTISTS', () {
    final tags = Tags()
      ..audioId = 'x'
      ..add('ARTIST', 'A & B; C');
    final s = songFromTags(
      tags: tags,
      path: '/a/b.flac',
      size: 0,
      modified: DateTime.utc(2026),
    );
    expect(s.artists, ['A & B; C']);
    expect(s.title, 'b');
  });

  test('takes each ARTIST of several as one', () {
    final tags = Tags()
      ..audioId = 'x'
      ..add('ARTIST', 'Alice')
      ..add('ARTIST', 'Bob & Co')
      ..add('ARTIST', ' ');
    final s = songFromTags(
      tags: tags,
      path: '/a/b.flac',
      size: 0,
      modified: DateTime.utc(2026),
    );
    expect(s.artists, ['Alice', 'Bob & Co']);
    expect(s.artist, 'Alice / Bob & Co');
  });

  test('limits gain by the peak', () {
    double gain(String gain, [String? peak]) =>
        (Tags()
              ..add('REPLAYGAIN_TRACK_GAIN', gain)
              ..add('REPLAYGAIN_TRACK_PEAK', peak ?? ''))
            .loudness
            .factor(const ReplayGain(mode: ReplayGainMode.track));
    expect(gain('+20 dB', '0.5'), 2);
    expect(gain('+6 dB'), closeTo(2, 0.01));
    expect(gain('-20.0 dB', '1.0'), closeTo(0.1, 1e-9));
    expect(
      Tags().loudness.factor(const ReplayGain(mode: ReplayGainMode.track)),
      1,
    );
  });

  test('follows the ReplayGain settings', () {
    final loudness =
        (Tags()
              ..add('REPLAYGAIN_TRACK_GAIN', '-6 dB')
              ..add('REPLAYGAIN_TRACK_PEAK', '0.5')
              ..add('R128_ALBUM_GAIN', '${-16 * 256}'))
            .loudness;
    double db(double factor) => 20 * math.log(factor) / math.ln10;
    expect(
      db(loudness.factor(const ReplayGain(mode: ReplayGainMode.track))),
      closeTo(-6, 1e-9),
    );
    const album = ReplayGain(mode: ReplayGainMode.album);
    expect(db(loudness.factor(album)), closeTo(-11, 1e-9));
    expect(
      db(
        loudness.factor(
          const ReplayGain(mode: ReplayGainMode.track, preamp: 3),
        ),
      ),
      closeTo(-3, 1e-9),
    );
    expect(
      loudness.factor(const ReplayGain(mode: ReplayGainMode.track, preamp: 15)),
      2,
    );
    expect(
      db(
        loudness.factor(
          const ReplayGain(
            mode: ReplayGainMode.track,
            preamp: 15,
            preventClipping: false,
          ),
        ),
      ),
      closeTo(9, 1e-9),
    );
    expect(loudness.factor(const ReplayGain()), 1);

    final albumOnly = (Tags()..add('REPLAYGAIN_ALBUM_GAIN', '-3 dB')).loudness;
    expect(
      db(albumOnly.factor(const ReplayGain(mode: ReplayGainMode.track))),
      closeTo(-3, 1e-9),
    );

    const quiet = ReplayGain(
      mode: ReplayGainMode.track,
      untagged: -4,
      preamp: 5,
    );
    expect(db(Tags().loudness.factor(quiet)), closeTo(-4, 1e-9));
    const loud = ReplayGain(mode: ReplayGainMode.track, untagged: 6);
    expect(db(Tags().loudness.factor(loud)), closeTo(6, 1e-9));
  });

  /// Rewrites a fixture's bytes into a file of its own.
  String altered(String name, List<int> Function(List<int>) change) {
    final directory = temporaryFolder();
    final file = File('${directory.path}/$name')
      ..writeAsBytesSync(
        change(File('test/fixtures/$name').readAsBytesSync().toList()),
      );
    return file.path;
  }

  test('a damaged picture leaves the other tags', () {
    final path = altered('song.flac', (bytes) {
      var at = 4;
      while (bytes[at] & 0x7F != 6) {
        at += 4 + (bytes[at + 1] << 16 | bytes[at + 2] << 8 | bytes[at + 3]);
      }
      return bytes..setRange(at + 8, at + 12, [0x7F, 0xFF, 0xFF, 0xFF]);
    });
    final tags = readTags(path, withPicture: true);
    expect(tags.first('TITLE'), '夜明けの歌');
    expect(tags.picture, isNull);
  });

  test('an ID3 tag in front of FLAC only adds what is missing', () {
    List<int> frame(String id, String text) => [
      ...id.codeUnits, 0, 0, 0, text.length + 1, 0, 0, 3, ...text.codeUnits, //
    ];
    final frames = [...frame('TPE1', 'Other'), ...frame('TCOM', 'x')];
    final year = frame('TDRC', '1999');
    final path = altered(
      'song.flac',
      (bytes) => [
        ...'ID3'.codeUnits, 4, 0, 0, 0, 0, 0, frames.length + year.length, //
        ...frames, ...year, ...bytes,
      ],
    );
    final tags = readTags(path);
    final plain = readTags('test/fixtures/song.flac');
    expect(tags.all('ARTIST'), plain.all('ARTIST'));
    expect(
      tags.all('DATE'),
      plain.all('DATE').isEmpty ? ['1999'] : plain.all('DATE'),
    );
    expect(tags.audioId, plain.audioId);
  });

  group('reads text that declares no encoding', () {
    /// An MP3 file with [texts] in ID3v2 frames that say Latin-1, or with [behind] in ID3v1.
    Tags read(Map<String, List<int>> texts, {List<List<int>>? behind}) {
      final frames = [
        for (final MapEntry(key: id, value: text) in texts.entries) ...[
          ...id.codeUnits, 0, 0, 0, text.length + 1, 0, 0, 0, ...text, //
        ],
      ];
      List<int> field(List<int> text) => [
        ...text.take(30),
        for (var i = text.length; i < 30; i++) 0,
      ];
      return readTags(
        withPicture: true,
        altered(
          'song.mp3',
          (bytes) => [
            ...'ID3'.codeUnits, 3, 0, 0, 0, 0, //
            frames.length >> 7, frames.length & 127, ...frames,
            // A frame of its own, without the tags of the fixture
            0xFF, 0xFB, 0x90, 0x00, ...List.filled(1000, 0),
            if (behind != null) ...[
              ...'TAG'.codeUnits, for (final text in behind) ...field(text), //
              ...List.filled(125 - 30 * behind.length, 0),
            ],
          ],
        ),
      );
    }

    test('in GBK and Big5, by all of a file together', () {
      final mainland = read({
        'TIT2': gbk.encode('晴天'),
        'TPE1': gbk.encode('周杰伦'),
        'TALB': gbk.encode('叶惠美'),
      });
      expect(mainland.first('TITLE'), '晴天');
      expect(mainland.first('ARTIST'), '周杰伦');
      expect(mainland.first('ALBUM'), '叶惠美');
      final taiwan = read({
        'TIT2': big5.encode('愛在西元前'),
        'TPE1': big5.encode('周杰倫'),
        'TALB': big5.encode('范特西'),
      });
      expect(taiwan.first('TITLE'), '愛在西元前');
      expect(taiwan.first('ARTIST'), '周杰倫');
      expect(taiwan.first('ALBUM'), '范特西');
    });

    test('in the fields of ID3v1, cut within a character', () {
      final tags = read(
        const {},
        behind: [
          gbk.encode('a${'我' * 20}'),
          gbk.encode('五月天'),
          gbk.encode('自传'),
        ],
      );
      expect(tags.first('TITLE'), 'a${'我' * 14}');
      expect(tags.first('ARTIST'), '五月天');
      expect(tags.first('ALBUM'), '自传');
    });

    test('but not Western text as Chinese', () {
      for (final text in [
        'Björk', 'Sigur Rós', 'Ágætis byrjun', 'Motörhead', 'Für Elise', //
        'Édith Piaf', 'Los Ángeles Azules', 'Mötley Crüe', 'Åse', 'Ænima',
        'CORAÇÃO', 'CANÇÕES DE AMOR', 'MAÇÃ', 'GRÖßE',
      ]) {
        final tags = read({'TIT2': latin1.encode(text)});
        expect(tags.first('TITLE'), text);
      }
    });

    test('of a picture too, though its name differs from the rest', () {
      final tags = read({
        'TIT2': latin1.encode('Plain'),
        'APIC': [...'image/png'.codeUnits, 0, 3, 0xE9, 0, 1, 2, 3],
      });
      expect(tags.first('TITLE'), 'Plain');
    });

    test('in GBK where the song is Japanese', () {
      for (final text in ['君の知らない物語', 'さよなら', '残酷な天使のテーゼ']) {
        final tags = read({'TIT2': gbk.encode(text)});
        expect(tags.first('TITLE'), text);
      }
    });

    test('in Shift JIS', () {
      final tags = read({
        'TIT2': [0x96, 0xE9, 0x82, 0xC9, 0x8B, 0xEC, 0x82, 0xAF, 0x82, 0xE9],
        'TPE1': [0x95, 0xC4, 0x92, 0xC3, 0x8C, 0xBA, 0x8E, 0x74],
        'TALB': [0x83, 0x58, 0x83, 0x5E, 0x81, 0x5B],
      });
      expect(tags.first('TITLE'), '夜に駆ける');
      expect(tags.first('ARTIST'), '米津玄師');
      expect(tags.first('ALBUM'), 'スター');
      final short = read({
        'TIT2': [0x97, 0xF6],
      });
      expect(short.first('TITLE'), '恋');
    });

    test('but not the quotes of Windows as Japanese', () {
      for (final bytes in [
        [...'Don'.codeUnits, 0x92, ...'t Stop'.codeUnits],
        [0x93, ...'Heroes'.codeUnits, 0x94],
        [...'l'.codeUnits, 0x92, 0xE9, ...'t'.codeUnits, 0xE9],
        [0x93, 0xC0, ...' la carte'.codeUnits, 0x94],
      ]) {
        final tags = read({'TIT2': bytes});
        expect(tags.first('TITLE'), latin1.decode(bytes));
      }
    });

    test('in two encodings, after two programs wrote to it', () {
      final tags = read({
        'TIT2': gbk.encode('月亮代表我的心'),
        'TPE1': utf8.encode('邓丽君'),
      });
      expect(tags.first('TITLE'), '月亮代表我的心');
      expect(tags.first('ARTIST'), '邓丽君');
    });

    test('in UTF-8, though it says Latin-1', () {
      final tags = read({'TIT2': utf8.encode('晴天 Björk')});
      expect(tags.first('TITLE'), '晴天 Björk');
    });
  });

  test('counts the frames of an MP3 file whose bitrate varies', () {
    List<int> frames(int count, int Function(int i) bitrate) => [
      for (var i = 0; i < count; i++) ...[
        0xFF, 0xFB, bitrate(i) << 4, 0x00, //
        ...List.filled(144000 * _kbps[bitrate(i)]! ~/ 44100 - 4, 0),
      ],
    ];
    Duration length(List<int> audio) =>
        readTags(altered('song.mp3', (_) => audio)).duration;
    const seconds = 400 * 1152 / 44100;
    // Quiet at the start, as songs often are
    final varied = length(frames(400, (i) => i < 40 ? 1 : 9 + i % 3));
    expect(varied.inMilliseconds, closeTo(seconds * 1000, 30));
    final constant = length(frames(400, (_) => 9));
    expect(constant.inMilliseconds, closeTo(seconds * 1000, 100));
  });

  test('adds up the fragments of an MP4 file without a length', () {
    List<int> be(int v) => [
      for (final s in const [24, 16, 8, 0]) v >> s & 255,
    ];
    List<int> atom(String type, List<int> body) => [
      ...be(body.length + 8), ...type.codeUnits, ...body, //
    ];
    final header = [...be(0), ...be(0), ...be(0), ...be(44100), ...be(0)];
    final moov = atom('moov', [
      ...atom('mvhd', [...header, ...be(0)]),
      ...atom(
        'mvex',
        atom('trex', [
          ...be(0),
          ...be(1),
          ...be(1),
          ...be(1024),
          ...be(0),
          ...be(0),
        ]),
      ),
      ...atom('trak', [
        ...atom('tkhd', [
          ...be(0),
          ...be(0),
          ...be(0),
          ...be(1),
          ...be(0),
          ...be(0),
        ]),
        ...atom('mdia', [
          ...atom('mdhd', [...header, ...be(0)]),
          ...atom('hdlr', [...be(0), ...be(0), ...'soun'.codeUnits]),
        ]),
      ]),
    ]);
    List<int> fragment(List<int> run) => [
      ...atom(
        'moof',
        atom('traf', [
          ...atom('tfhd', [...be(0), ...be(1)]),
          ...atom('trun', run),
        ]),
      ),
      ...atom('mdat', List.filled(100, 1)),
    ];
    final path = altered(
      'aac.m4a',
      (_) => [
        ...atom('ftyp', 'isom    '.codeUnits), ...moov,
        // 1000 samples as long as all, then two that give their own
        ...fragment([...be(0), ...be(1000)]),
        ...fragment([...be(0x100), ...be(2), ...be(44100), ...be(22050)]),
      ],
    );
    expect(
      readTags(path).duration.inMilliseconds,
      closeTo(1000 * 1024 / 44.1 + 1500, 2),
    );
  });

  test('names the genres ID3 writes as numbers', () {
    List<String> genres(String text) {
      final path = altered(
        'song.mp3',
        (_) => [
          ...'ID3'.codeUnits, 3, 0, 0, 0, 0, 0, text.length + 11, //
          ...'TCON'.codeUnits, 0, 0, 0, text.length + 1, 0, 0, 0, //
          ...text.codeUnits,
        ],
      );
      return readTags(path).list('GENRE');
    }

    expect(genres('17'), ['Rock']);
    expect(genres('(17)Rock'), ['Rock']);
    expect(genres('(4)Eurodisco'), ['Disco', 'Eurodisco']);
    expect(genres('(51)(39)'), ['Techno-Industrial', 'Noise']);
    expect(genres('(80)'), ['Folk']);
    expect(genres('(191)'), ['Psybient']);
    expect(genres('(999)'), ['(999)']);
    expect(genres('(Neo) Soul'), ['(Neo) Soul']);
  });

  test('reads what is missing from the APE tag of an MP3 file', () {
    List<int> le(int v) => [for (var i = 0; i < 4; i++) v >> 8 * i & 255];
    List<int> item(String key, List<int> value, {int flags = 0}) => [
      ...le(value.length), ...le(flags), ...key.codeUnits, 0, ...value, //
    ];
    final items = [
      ...item('REPLAYGAIN_TRACK_GAIN', '-6.500000 dB'.codeUnits),
      ...item('REPLAYGAIN_TRACK_PEAK', '0.900000'.codeUnits),
      ...item('Cover Art (Front)', [1, 2, 3], flags: 2),
      ...item('Artist', utf8.encode('Alice\u0000Bob')),
      ...item('Title', 'Ape'.codeUnits),
      ...item('Year', '1999'.codeUnits),
    ];
    List<int> edge(int flag) => [
      ...'APETAGEX'.codeUnits, ...le(2000), ...le(items.length + 32), //
      ...le(6), 0, 0, 0, flag, ...List.filled(8, 0),
    ];
    Tags read(List<int> behind, {bool tagged = false}) => readTags(
      altered(
        'song.mp3',
        (bytes) => [
          if (tagged)
            ...bytes
          else ...[
            0xFF, 0xFB, 0x90, 0x00, ...List.filled(1000, 0), //
          ],
          ...behind,
        ],
      ),
    );
    final id3v1 = [
      ...'TAGCut'.codeUnits, ...List.filled(122, 0), //
    ];
    final plain = read(const []);
    for (final behind in [
      [...edge(0xA0), ...items, ...edge(0x80)],
      [...items, ...edge(0)],
      [...items, ...edge(0), ...id3v1],
    ]) {
      final tags = read(behind);
      expect(tags.loudness.trackGain, -6.5);
      expect(tags.loudness.trackPeak, 0.9);
      expect(tags.all('ARTIST'), ['Alice', 'Bob']);
      expect(tags.first('TITLE'), 'Ape');
      expect(tags.first('DATE'), '1999');
      expect(tags.audioId, plain.audioId);
    }
    // What ID3v2 says stays
    final tagged = read([...items, ...edge(0)], tagged: true);
    expect(tagged.first('TITLE'), '夜明けの歌');
    expect(tagged.loudness.trackGain, isNot(-6.5));
    final gain = item('REPLAYGAIN_TRACK_GAIN', '-6.5 dB'.codeUnits);
    final old = item('Artists', 'Old'.codeUnits);
    final stale = [...gain, ...old, ...edge(0)]
      ..[gain.length + old.length + 12] = gain.length + old.length + 32;
    expect(read(stale).first('ARTISTS'), 'Old');
    expect(read(stale, tagged: true).all('ARTISTS'), isNot(contains('Old')));
    // One that claims to be larger than the file holds nothing
    final broken = read(edge(0));
    expect(broken.loudness.trackGain, isNull);
  });

  test('songs and covers keep the identity that saved data knows them by', () {
    const songs = {
      'aac.m4a': '6371871341ffa996ea8c638a53b2287f',
      'alac.m4a': '4ca517c2133681de381b0ec42edc22a9',
      'song.aac': '578b2c2b0db4a234d000bb846c5f9751',
      'song.flac': 'f92951abe8308de3f54a91cda07e7faa',
      'song.mp3': 'd577d017459cf11e0577f5598d051dc7',
      'song.ogg': '62e85dcbd4ef49d4dab6af14751fd570',
      'song.opus': 'eb0dbdf8cb5f9bdfa231fd4cb7a9cb6a',
      'song.wav': '0e418a253d541bab57b6faa6867aa1f5',
    };
    for (final MapEntry(key: name, value: id) in songs.entries) {
      expect(readTags('test/fixtures/$name').audioId, id, reason: name);
    }
    expect(
      readTags('test/fixtures/song.mp3', withPicture: true).pictureId,
      'b24433831446c7737758f841e123b801',
    );
  });

  test('tags behind MP3 audio do not change its identity', () {
    final plain = readTags('test/fixtures/song.mp3').audioId;
    const value = 'REPLAYGAIN_TRACK_GAIN';
    List<int> le(int v) => [v & 255, v >> 8, 0, 0];
    final item = [...le(1), ...le(0), ...value.codeUnits, 0, 0x31];
    List<int> edge(int flag) => [
      ...'APETAGEX'.codeUnits, ...le(2000), ...le(item.length + 32), //
      ...le(1), 0, 0, 0, flag, 0, 0, 0, 0, 0, 0, 0, 0,
    ];
    final path = altered(
      'song.mp3',
      (bytes) => [
        ...bytes, ...edge(0xA0), ...item, ...edge(0x80), //
        ...'TAG'.codeUnits, ...List.filled(125, 0),
      ],
    );
    expect(readTags(path).audioId, plain);
  });

  for (final name in ['song.ogg', 'song.opus']) {
    test('rewriting the pages of $name does not change its identity', () {
      final path = altered(name, (bytes) {
        final out = <int>[];
        var at = 0;
        while (at < bytes.length) {
          final count = bytes[at + 26];
          final head = bytes.sublist(at, at + 27);
          final lacing = bytes.sublist(at + 27, at + 27 + count);
          at += 27 + count;
          // The second half of each page goes onto a page of its own.
          final half = count ~/ 2;
          for (final part in [lacing.sublist(0, half), lacing.sublist(half)]) {
            if (part.isEmpty) continue;
            final size = part.fold(0, (a, b) => a + b);
            out.addAll([
              ...head.sublist(0, 18), 9, 9, 0, 0, 1, 2, 3, 4, part.length, //
              ...part, ...bytes.sublist(at, at + size),
            ]);
            at += size;
          }
        }
        return out;
      });
      expect(
        File(path).readAsBytesSync(),
        isNot(hasLength(File('test/fixtures/$name').lengthSync())),
      );
      expect(readTags(path).audioId, readTags('test/fixtures/$name').audioId);
    });
  }

  test('survives truncated files', () {
    final directory = temporaryFolder();
    for (final file in Directory('test/fixtures').listSync().cast<File>()) {
      final bytes = file.readAsBytesSync();
      for (final size in [0, 3, 11, 40, 100, 300, bytes.length ~/ 2]) {
        if (size > bytes.length) continue;
        final cut = File('${directory.path}/cut')
          ..writeAsBytesSync(bytes.sublist(0, size));
        try {
          readTags(cut.path, withPicture: true);
        } on RangeError {
          // The scanner skips such files
        }
      }
    }
  });
}
