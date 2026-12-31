import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../model/song.dart';
import 'database.dart';

/// A song's place in a playlist.
/// Compared by identity, since a playlist may hold the same song twice.
class PlaylistEntry {
  PlaylistEntry(this.songId);

  PlaylistEntry.of(Song song) : this(song.id);

  final int songId;
}

@immutable
class Playlist {
  const Playlist({required this.id, required this.name, required this.songs});

  final int id;
  final String name;
  final List<PlaylistEntry> songs;

  Playlist copyWith({String? name, List<PlaylistEntry>? songs}) =>
      Playlist(id: id, name: name ?? this.name, songs: songs ?? this.songs);
}

/// Favorites and playlists.
class Collections extends ChangeNotifier {
  Collections(this._database);

  final Database _database;

  /// When each favorite became one, the earliest first.
  Map<int, DateTime> _favorites = {};
  List<Playlist> _playlists = [];

  /// The ids of the favorites, the latest first.
  List<int> get favorites => _favorites.keys.toList().reversed.toList();
  List<Playlist> get playlists => _playlists;
  Playlist? playlist(int id) => _playlists.where((p) => p.id == id).firstOrNull;
  bool isFavorite(Song song) => _favorites.containsKey(song.id);

  /// Emits when a change could not be saved, and so was taken back.
  Stream<void> get unsaved => _unsaved.stream;
  final _unsaved = StreamController<void>.broadcast();

  /// How many changes were made, to tell whether one came while [load] read.
  int _changes = 0;

  /// How many changes are being taken back.
  int _reverting = 0;

  /// Saves a [change] that already shows, or goes back to what is saved.
  Future<void> _save(Future<void> Function() change) async {
    _changes++;
    try {
      await _database.write(() {
        if (_reverting > 0) throw StateError('It builds on one not saved');
        return change();
      });
    } on Object catch (e) {
      debugPrint('Could not save the collections: $e');
      _reverting++;
      try {
        await load();
      } on Object {
        // What is saved can't be read either, as when the disk is gone
      }
      if (--_reverting == 0) _unsaved.add(null);
    }
  }

  Future<void> load() async {
    int changes;
    (Map<int, DateTime>, List<Playlist>) saved;
    do {
      changes = _changes;
      await _database.settled;
      saved = await _read();
    } while (changes != _changes);
    _favorites = saved.$1;
    _playlists = saved.$2;
    notifyListeners();
  }

  Future<(Map<int, DateTime>, List<Playlist>)> _read() async {
    final songs = _database.songs;
    final favorites = await (_database.select(
      songs,
    )..where((s) => s.favoritedAt.isNotNull())).get();
    final playlists = await (_database.select(
      _database.playlists,
    )..orderBy([(p) => OrderingTerm(expression: p.position)])).get();
    final entries = <int, List<PlaylistEntry>>{};
    final rows = await (_database.select(
      _database.playlistSongs,
    )..orderBy([(s) => OrderingTerm(expression: s.position)])).get();
    for (final row in rows) {
      (entries[row.playlistId] ??= []).add(PlaylistEntry(row.songId));
    }
    return (
      _byTime({for (final s in favorites) s.id: s.favoritedAt!}),
      [
        for (final p in playlists)
          Playlist(id: p.id, name: p.name, songs: entries[p.id] ?? const []),
      ],
    );
  }

  static Map<int, DateTime> _byTime(Map<int, DateTime> favorites) =>
      Map.fromEntries(
        favorites.entries.toList()..sort((a, b) => a.value.compareTo(b.value)),
      );

  /// Returns a function that undoes it, as all edits here do.
  /// Undoing leaves alone whatever else changed since.
  VoidCallback toggleFavorite(Song song) {
    final before = _favorites[song.id];
    _setFavorites({song.id: before == null ? DateTime.now().toUtc() : null});
    return () => _setFavorites({song.id: before});
  }

  VoidCallback addFavorites(List<Song> songs) {
    final added = {
      for (final song in songs)
        if (!_favorites.containsKey(song.id)) song.id,
    };
    final now = DateTime.now().toUtc();
    _setFavorites({
      // Each a little later, to keep their order
      for (final (i, id) in added.indexed)
        id: now.add(Duration(microseconds: i)),
    });
    return () => _setFavorites({for (final id in added) id: null});
  }

  /// Sets when songs became favorites, or null for those that are none.
  void _setFavorites(Map<int, DateTime?> changes) {
    _favorites = _byTime({
      for (final MapEntry(:key, :value) in {..._favorites, ...changes}.entries)
        key: ?value,
    });
    notifyListeners();
    _save(
      () => _database.batch((batch) {
        for (final MapEntry(:key, :value) in changes.entries) {
          batch.update(
            _database.songs,
            SongsCompanion(favoritedAt: Value(value)),
            where: (s) => s.id.equals(key),
          );
        }
      }),
    );
  }

  /// Replaces every saved favorite and playlist, for a backup.
  /// Runs inside a [Database.write], and needs a [load] after it.
  Future<void> replace({
    required Map<int, DateTime> favorites,
    required List<PlaylistRow> playlists,
    required List<PlaylistSongRow> songs,
  }) => _database.batch((batch) {
    batch.update(
      _database.songs,
      const SongsCompanion(favoritedAt: Value(null)),
    );
    for (final MapEntry(:key, :value) in favorites.entries) {
      batch.update(
        _database.songs,
        SongsCompanion(favoritedAt: Value(value)),
        where: (s) => s.id.equals(key),
      );
    }
    batch
      ..deleteAll(_database.playlists)
      ..insertAll(_database.playlists, playlists)
      ..insertAll(_database.playlistSongs, songs);
  });

  static List<T> _insert<T>(Iterable<T> items, int at, T item) {
    final out = items.toList();
    return out..insert(at.clamp(0, out.length), item);
  }

  Playlist createPlaylist(String name, [List<Song> songs = const []]) {
    final playlist = Playlist(
      id: _freshId(),
      name: name,
      songs: songs.map(PlaylistEntry.of).toList(),
    );
    _setPlaylists([..._playlists, playlist]);
    return playlist;
  }

  int _freshId() => _playlists.fold(0, (max, p) => p.id > max ? p.id : max) + 1;

  void _setPlaylists(List<Playlist> playlists) {
    final before = {for (final (i, p) in _playlists.indexed) p.id: (i, p)};
    _playlists = playlists;
    notifyListeners();
    _save(
      () => _database.batch((batch) {
        final kept = {for (final p in playlists) p.id};
        batch.deleteWhere(
          _database.playlists,
          (p) => p.id.isIn(before.keys.where((id) => !kept.contains(id))),
        );
        for (final (i, playlist) in playlists.indexed) {
          final old = before[playlist.id];
          if (old == null || old.$1 != i || old.$2.name != playlist.name) {
            batch.insert(
              _database.playlists,
              PlaylistRow(id: playlist.id, name: playlist.name, position: i),
              onConflict: DoUpdate(
                (_) => PlaylistsCompanion(
                  name: Value(playlist.name),
                  position: Value(i),
                ),
              ),
            );
          }
          if (identical(old?.$2.songs, playlist.songs)) continue;
          batch
            ..deleteWhere(
              _database.playlistSongs,
              (s) => s.playlistId.equals(playlist.id),
            )
            ..insertAll(_database.playlistSongs, [
              for (final (at, entry) in playlist.songs.indexed)
                PlaylistSongRow(
                  playlistId: playlist.id,
                  position: at,
                  songId: entry.songId,
                ),
            ]);
        }
      }),
    );
  }

  void _edit(int id, Playlist Function(Playlist) edit) =>
      _setPlaylists([for (final p in _playlists) p.id == id ? edit(p) : p]);

  void _editSongs(
    int id,
    List<PlaylistEntry> Function(List<PlaylistEntry>) edit,
  ) => _edit(id, (p) => p.copyWith(songs: edit(p.songs)));

  VoidCallback renamePlaylist(int id, String name) {
    final before = playlist(id)!.name;
    _edit(id, (p) => p.copyWith(name: name));
    return () => _edit(id, (p) => p.copyWith(name: before));
  }

  VoidCallback deletePlaylist(int id) {
    final at = _playlists.indexWhere((p) => p.id == id);
    final deleted = _playlists[at];
    _setPlaylists(_playlists.where((p) => p.id != id).toList());
    return () {
      // A playlist made since may have taken the number
      final back = playlist(id) == null
          ? deleted
          : Playlist(id: _freshId(), name: deleted.name, songs: deleted.songs);
      _setPlaylists(_insert(_playlists, at, back));
    };
  }

  VoidCallback movePlaylist(int from, int to) {
    final id = _playlists[from].id;
    void place(int at) {
      final moved = playlist(id);
      if (moved == null) return;
      _setPlaylists(_insert(_playlists.where((p) => p.id != id), at, moved));
    }

    place(to);
    return () => place(from);
  }

  VoidCallback addToPlaylist(int id, List<Song> songs) {
    final added = songs.map(PlaylistEntry.of).toSet();
    _editSongs(id, (refs) => [...refs, ...added]);
    return () => _editSongs(
      id,
      (refs) => refs.where((r) => !added.contains(r)).toList(),
    );
  }

  VoidCallback removeFromPlaylist(int id, Set<PlaylistEntry> removed) {
    final before = playlist(id)!.songs;
    _editSongs(id, (refs) => refs.where((r) => !removed.contains(r)).toList());
    return () => _editSongs(id, (refs) {
      final out = refs.toList();
      for (final (at, ref) in before.indexed) {
        if (removed.contains(ref) && !out.contains(ref)) {
          out.insert(at.clamp(0, out.length), ref);
        }
      }
      return out;
    });
  }

  /// Moves [ref] to sit before [before], or last when that is null.
  VoidCallback moveInPlaylist(
    int id,
    PlaylistEntry ref,
    PlaylistEntry? before,
  ) {
    final from = playlist(id)!.songs.indexOf(ref);
    _editSongs(id, (refs) {
      final rest = refs.where((r) => r != ref).toList();
      final at = before == null ? rest.length : rest.indexOf(before);
      return _insert(rest, at, ref);
    });
    return () => _editSongs(
      id,
      (refs) => refs.contains(ref)
          ? _insert(refs.where((r) => r != ref), from, ref)
          : refs,
    );
  }
}
