import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/tags/read_tags.dart';

import '../../support/data.dart';

void main() {
  String path(String name) => 'test/fixtures/$name';

  for (final name in const [
    'song.flac', 'song.mp3', 'song-v23.mp3', 'aac.m4a', 'alac.m4a', //
    'song.opus', 'song.ogg',
  ]) {
    group('in $name', () {
      final tags = readTags(path(name), withPicture: true);

      test('finds every tag', () {
        expect(tags.first('TITLE'), '夜明けの歌');
        expect(tags.first('ARTIST'), '甲 feat. 乙');
        expect(tags.list('ARTISTS'), ['甲', '乙']);
        expect(tags.first('ALBUM'), 'Album');
        expect(tags.list('GENRE'), ['J-pop', 'Anison']);
        expect(tags.list('LANGUAGE'), ['jpn', 'eng']);
        expect(tags.first('TRACKNUMBER'), startsWith('3'));
        expect(tags.first('LYRICS'), '[00:01.00]line');
        expect(tags.loudness.trackGain, closeTo(-6, 0.1));
      });

      test('finds its length', () {
        expect(tags.duration.inMilliseconds, closeTo(500, 80));
      });

      test('finds the cover, also later by its identity', () {
        expect(tags.picture, File(path('cover.png')).readAsBytesSync());
        expect(readPicture(path(name), tags.pictureId!), tags.picture);
        expect(readPicture(path(name), 'another'), isNull);
      });
    });
  }

  test('finds the RIFF info of a WAV file, and its length', () {
    final tags = readTags(path('song.wav'));
    expect(tags.first('TITLE'), 'Wave');
    expect(tags.first('ARTIST'), 'Someone');
    expect(tags.duration.inMilliseconds, closeTo(500, 5));
  });

  test('finds the length of an AAC file, which has no tags', () {
    final tags = readTags(path('song.aac'));
    expect(tags.fields, isEmpty);
    expect(tags.duration.inMilliseconds, closeTo(500, 80));
  });

  // These are in the databases of users, who would lose what they did with their songs
  group('the identity never changes', () {
    for (final MapEntry(key: name, value: id) in const {
      'aac.m4a': '6371871341ffa996ea8c638a53b2287f',
      'alac.m4a': '4ca517c2133681de381b0ec42edc22a9',
      'song.aac': '578b2c2b0db4a234d000bb846c5f9751',
      'song.flac': 'f92951abe8308de3f54a91cda07e7faa',
      'song.mp3': 'd577d017459cf11e0577f5598d051dc7',
      'song.ogg': '62e85dcbd4ef49d4dab6af14751fd570',
      'song.opus': 'eb0dbdf8cb5f9bdfa231fd4cb7a9cb6a',
      'song.wav': '0e418a253d541bab57b6faa6867aa1f5',
    }.entries) {
      test('of the audio in $name', () {
        expect(readTags(path(name)).audioId, id);
      });
    }

    test('of a cover', () {
      final tags = readTags(path('song.mp3'), withPicture: true);
      expect(tags.pictureId, 'b24433831446c7737758f841e123b801');
    });
  });

  test('a damaged cover leaves the other tags of a FLAC file', () {
    final damaged = alteredFixture('song.flac', (bytes) {
      var at = 4;
      while (bytes[at] & 0x7F != 6) {
        at += 4 + (bytes[at + 1] << 16 | bytes[at + 2] << 8 | bytes[at + 3]);
      }
      return bytes..setRange(at + 8, at + 12, [0x7F, 0xFF, 0xFF, 0xFF]);
    });
    final tags = readTags(damaged, withPicture: true);
    expect(tags.first('TITLE'), '夜明けの歌');
    expect(tags.picture, isNull);
  });
}
