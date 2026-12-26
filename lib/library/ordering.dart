import 'package:flutter/foundation.dart';

import '../data/settings.dart';
import '../model/song.dart';
import 'song_group.dart';
import 'sort.dart';

/// Groups in order, with what each was sorted by unless that was a date or a number of songs.
typedef SortedGroups = ({List<SongGroup> groups, List<String>? keys});

final _sortedAlbums = Expando<Map<AlbumSort, SortedGroups>>();

SortedGroups sortAlbums(List<SongGroup> albums, AlbumSort sort) =>
    (_sortedAlbums[albums] ??= {})[sort] ??= switch (sort) {
      AlbumSort.title => (
        groups: albums,
        keys: [for (final g in albums) g.sortKey],
      ),
      AlbumSort.artist => () {
        final keys = {
          for (final g in albums) g: sortKeyOf(g.songs.first.albumKey.$2),
        };
        final out = _stable(albums, (a, b) => keys[a]!.compareTo(keys[b]!));
        return (groups: out, keys: [for (final g in out) keys[g]!]);
      }(),
      AlbumSort.year => () {
        int? year(SongGroup g) => yearOf(g.songs.first.date);
        // The newest first, and those without a year last
        final out = _stable(
          albums,
          (a, b) => (year(b) ?? -1).compareTo(year(a) ?? -1),
        );
        return (groups: out, keys: [for (final g in out) '${year(g) ?? '#'}']);
      }(),
      AlbumSort.added => () {
        int added(SongGroup g) =>
            g.songs.fold(0, (latest, s) => s.added > latest ? s.added : latest);
        return (
          groups: _stable(albums, (a, b) => added(b).compareTo(added(a))),
          keys: null,
        );
      }(),
    };

final _sortedGroups = Expando<Map<GroupSort, SortedGroups>>();

SortedGroups sortGroups(
  List<SongGroup> groups,
  GroupSort sort,
) => (_sortedGroups[groups] ??= {})[sort] ??= switch (sort) {
  GroupSort.name => (groups: groups, keys: [for (final g in groups) g.sortKey]),
  GroupSort.songs => (
    groups: _stable(groups, (a, b) => b.songs.length.compareTo(a.songs.length)),
    keys: null,
  ),
};

/// Songs in order, with the key each was sorted by unless that was the date.
typedef SortedSongs = ({List<Song> songs, List<String>? keys});

final _sorted = Expando<Map<SongSort, SortedSongs>>();

/// Sorted copies are kept for as long as the library list itself.
SortedSongs sortSongs(List<Song> songs, SongSort sort) =>
    (_sorted[songs] ??= {})[sort] ??= switch (sort) {
      SongSort.title => (
        songs: songs,
        keys: [for (final s in songs) s.sortKey],
      ),
      SongSort.artist => () {
        final names = <String, String?>{};
        for (final s in songs) {
          names[s.artist] ??= s.artistSort;
        }
        final keys = {
          for (final MapEntry(key: artist, value: name) in names.entries)
            artist: sortKeyOf(name ?? artist),
        };
        final out = _stable(
          songs,
          (a, b) => keys[a.artist]!.compareTo(keys[b.artist]!),
        );
        return (songs: out, keys: [for (final s in out) keys[s.artist]!]);
      }(),
      SongSort.added => (
        songs: _stable(songs, (a, b) => b.added.compareTo(a.added)),
        keys: null,
      ),
    };

/// Keeps title order among equals.
List<T> _stable<T>(List<T> items, int Function(T, T) compare) {
  final out = List.of(items);
  mergeSort(out, compare: compare);
  return out;
}
