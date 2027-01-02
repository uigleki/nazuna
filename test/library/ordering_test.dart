import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/library/ordering.dart';
import 'package:nazuna/library/song_group.dart';
import 'package:nazuna/library/sort.dart';

import '../support/songs.dart';

void main() {
  group('songs', () {
    final songs = [
      song('a', artist: 'The Beatles', artistSort: 'Beatles, The', added: 1),
      song('b', artist: 'Abba', added: 3),
      song('c', artist: 'Cher', added: 2),
    ];

    List<String> titles(SongSort sort) => [
      for (final song in sortSongs(songs, sort).songs) song.title,
    ];

    test('by title stay as the library has them', () {
      expect(titles(SongSort.title), ['a', 'b', 'c']);
    });

    test('by artist go by the name to sort that by', () {
      expect(titles(SongSort.artist), ['b', 'a', 'c']);
      expect(sortSongs(songs, SongSort.artist).keys!.map(letterOf), [
        'A', 'B', 'C', //
      ]);
    });

    test('by date have the newest first', () {
      expect(titles(SongSort.added), ['b', 'c', 'a']);
    });
  });

  group('albums', () {
    final albums = [
      SongGroup('A', [song('a', artist: 'Z', date: '1999', added: 1)]),
      SongGroup('B', [song('b', artist: 'Y', added: 3)]),
      SongGroup('C', [song('c', artist: 'X', date: '2020-05', added: 2)]),
    ];

    for (final (sort, names) in [
      (AlbumSort.title, ['A', 'B', 'C']),
      (AlbumSort.artist, ['C', 'B', 'A']),
      // Without a year comes last
      (AlbumSort.year, ['C', 'A', 'B']),
      (AlbumSort.added, ['B', 'C', 'A']),
    ]) {
      test('by ${sort.name} are in order', () {
        final sorted = sortAlbums(albums, sort).groups;
        expect([for (final album in sorted) album.name], names);
      });
    }
  });

  test('groups of as many songs stay in the order of their names', () {
    final groups = [
      SongGroup('A', [song('a')]),
      SongGroup('B', [song('b'), song('c')]),
      SongGroup('C', [song('d')]),
    ];
    final sorted = sortGroups(groups, GroupSort.songs).groups;
    expect([for (final group in sorted) group.name], ['B', 'A', 'C']);
  });
}
