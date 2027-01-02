import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:nazuna/library/tagged_song.dart';
import 'package:nazuna/library/tags/tags.dart';
import 'package:nazuna/model/song.dart';

void main() {
  Song tagged(Map<String, List<String>> fields) {
    final tags = Tags()..audioId = 'x';
    for (final MapEntry(:key, value: values) in fields.entries) {
      for (final value in values) {
        tags.add(key, value);
      }
    }
    return songFromTags(
      tags: tags,
      path: '/music/file.flac',
      size: 0,
      modified: DateTime.utc(2026),
    );
  }

  test('a song without a title is named after its file', () {
    expect(tagged({}).title, 'file');
  });

  test('one ARTIST is one name, whatever is in it', () {
    final song = tagged({
      'ARTIST': ['A & B; C'],
    });
    expect(song.artists, ['A & B; C']);
  });

  test('each of several ARTIST is a name', () {
    final song = tagged({
      'ARTIST': ['Alice', 'Bob & Co', ' '],
    });
    expect(song.artists, ['Alice', 'Bob & Co']);
    expect(song.artist, 'Alice / Bob & Co');
  });

  test('ARTISTS names everyone that ARTIST puts in one', () {
    final song = tagged({
      'ARTIST': ['Alice feat. Bob'],
      'ARTISTS': ['Alice', 'Bob'],
    });
    expect(song.artist, 'Alice feat. Bob');
    expect(song.artists, ['Alice', 'Bob']);
  });

  test('genres joined in one tag are told apart, and there once', () {
    final song = tagged({
      'GENRE': ['J-pop; Anison', 'J-pop'],
    });
    expect(song.genres, ['J-pop', 'Anison']);
  });

  test('the number of a track may come with that of all', () {
    final song = tagged({
      'TRACKNUMBER': ['3/12'],
    });
    expect(song.track, 3);
  });

  test('the sort tags give the names to sort by', () {
    final song = tagged({
      'TITLE': ['夢笑顔'],
      'TITLESORT': ['ゆめえがお'],
      'ARTISTSORT': ['Beatles, The'],
      'ALBUMSORT': ['あお'],
    });
    expect(
      song.sortKey,
      tagged({
        'TITLE': ['ゆめえがお'],
      }).sortKey,
    );
    expect((song.artistSort, song.albumSort), ('Beatles, The', 'あお'));
  });
}
