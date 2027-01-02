import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/scanner.dart';
import 'package:path/path.dart' as p;

import '../support/data.dart';

void main() {
  late String folder;
  setUp(() => folder = temporaryFolder().path);

  String at(String path) => p.joinAll([folder, ...path.split('/')]);

  /// The names of the files found in `music`, in the order they come in.
  List<String> found() => [
    for (final song in scanSync(ScanRequest(roots: [at('music')])).songs)
      p.split(p.relative(song.path, from: at('music'))).join('/'),
  ];

  test('finds audio files in every folder, and no others', () {
    copyFixture('song.flac', at('music/one.flac'));
    copyFixture('song.mp3', at('music/deep/two.MP3'));
    copyFixture('cover.png', at('music/cover.png'));
    expect(found(), ['deep/two.MP3', 'one.flac']);
  });

  group('of names that start with a dot', () {
    for (final name in [
      '...And Justice for All/One.flac',
      '.38 Special/Hold On Loosely.flac',
      '...Ready for It.flac',
    ]) {
      test('finds $name', () {
        copyFixture('song.flac', at('music/$name'));
        expect(found(), [name]);
      });
    }

    for (final name in [
      '.Trash-1000/files/gone.flac',
      '.trashed-1735000000-gone.flac',
      '.stversions/old.flac',
      '._song.flac',
    ]) {
      test('leaves out $name', () {
        copyFixture('song.flac', at('music/$name'));
        expect(found(), isEmpty);
      });
    }
  });

  group('of links', () {
    test('follows those to folders', () {
      copyFixture('song.flac', at('store/one.flac'));
      Directory(at('music')).createSync();
      Link(at('music/store')).createSync(at('store'));
      expect(found(), ['store/one.flac']);
    });

    test('goes around no circle', () {
      copyFixture('song.flac', at('music/one.flac'));
      Link(at('music/again')).createSync(at('music'));
      expect(found(), ['one.flac']);
    });

    test('finds a file that several lead to only once', () {
      copyFixture('song.flac', at('store/one.flac'));
      Directory(at('music')).createSync();
      Link(at('music/a')).createSync(at('store'));
      Link(at('music/b')).createSync(at('store'));
      expect(found(), ['a/one.flac']);
    });

    test('passes one that leads nowhere', () {
      copyFixture('song.flac', at('music/one.flac'));
      Link(at('music/broken')).createSync(at('nowhere'));
      expect(found(), ['one.flac']);
    });
  });

  test('leaves files unchanged', () {
    final file = File(copyFixture('song.flac', at('music/one.flac')));
    final before = (file.readAsBytesSync(), file.lastModifiedSync());
    found();
    expect(file.readAsBytesSync(), before.$1);
    expect(file.lastModifiedSync(), before.$2);
  });

  for (final fixture in Directory('test/fixtures').listSync().cast<File>()) {
    test('a cut ${p.basename(fixture.path)} stops no scan', () {
      final bytes = fixture.readAsBytesSync();
      final cut = File(at(p.basename(fixture.path)));
      for (final size in [0, 3, 11, 40, 100, 300, bytes.length ~/ 2]) {
        cut.writeAsBytesSync(bytes.take(size).toList());
        expect(() => readSong(cut.path), returnsNormally, reason: '$size');
      }
    });
  }
}
