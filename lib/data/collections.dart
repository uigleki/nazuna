import 'package:flutter/foundation.dart';

import '../library/song.dart';
import 'store.dart';

/// Points at a song by its audio, so it survives renames, moves, and retags.
/// The path tells copies apart and covers a file whose audio was replaced.
/// Compared by identity, since a playlist may hold the same song twice.
class SongRef {
  const SongRef(this.id, this.path);

  SongRef.of(Song song) : this(song.id, song.path);

  factory SongRef.fromJson(Object? json) {
    final [id, path] = (json! as List).cast<String>();
    return SongRef(id, path);
  }

  final String id;
  final String path;

  List<String> toJson() => [id, path];
}

@immutable
class Playlist {
  const Playlist({required this.id, required this.name, required this.songs});

  final int id;
  final String name;
  final List<SongRef> songs;

  Playlist copyWith({String? name, List<SongRef>? songs}) =>
      Playlist(id: id, name: name ?? this.name, songs: songs ?? this.songs);
}

/// Favorites and playlists.
class Collections extends ChangeNotifier {
  Collections(this._file);

  final JsonFile _file;
  Map<String, SongRef> _favorites = {};
  List<Playlist> _playlists = [];

  List<SongRef> get favorites => _favorites.values.toList().reversed.toList();
  List<Playlist> get playlists => _playlists;
  Playlist? playlist(int id) => _playlists.where((p) => p.id == id).firstOrNull;
  bool isFavorite(Song song) => _favorites.containsKey(song.id);

  Future<void> load() async {
    final json = await _file.read();
    if (json is! Map) return;
    _favorites = {
      for (final ref in (json['favorites'] as List).map(SongRef.fromJson))
        ref.id: ref,
    };
    _playlists = [
      for (final p in (json['playlists'] as List).cast<Map<String, Object?>>())
        Playlist(
          id: p['id']! as int,
          name: p['name']! as String,
          songs: (p['songs']! as List).map(SongRef.fromJson).toList(),
        ),
    ];
    notifyListeners();
  }

  void _changed() {
    notifyListeners();
    _file.write({
      'favorites': [for (final ref in _favorites.values) ref.toJson()],
      'playlists': [
        for (final p in _playlists)
          {
            'id': p.id,
            'name': p.name,
            'songs': [for (final ref in p.songs) ref.toJson()],
          },
      ],
    });
  }

  /// Returns a function that undoes it, as all edits here do. Undoing leaves
  /// alone whatever else changed since.
  VoidCallback toggleFavorite(Song song) {
    final refs = _favorites.values.toList();
    final at = refs.indexWhere((r) => r.id == song.id);
    if (at < 0) {
      _setFavorites([...refs, SongRef.of(song)]);
      return () => _setFavorites(
        _favorites.values.where((r) => r.id != song.id).toList(),
      );
    }
    final ref = refs.removeAt(at);
    _setFavorites(refs);
    return () {
      if (_favorites.containsKey(ref.id)) return;
      _setFavorites(_insert(_favorites.values, at, ref));
    };
  }

  VoidCallback addFavorites(List<Song> songs) {
    final added = {
      for (final song in songs)
        if (!_favorites.containsKey(song.id)) song.id: SongRef.of(song),
    };
    _setFavorites([..._favorites.values, ...added.values]);
    return () => _setFavorites(
      _favorites.values.where((r) => !added.containsKey(r.id)).toList(),
    );
  }

  void _setFavorites(List<SongRef> refs) {
    _favorites = {for (final r in refs) r.id: r};
    _changed();
  }

  /// Points favorites at where their songs are now, so that a file keeps its
  /// place even when its name and later its audio change.
  void follow(Song? Function(SongRef) resolve) {
    var moved = false;
    final refs = <SongRef>[];
    for (final ref in _favorites.values) {
      final song = resolve(ref);
      final same = song == null || (song.id == ref.id && song.path == ref.path);
      refs.add(same ? ref : SongRef.of(song));
      moved |= !same;
    }
    if (moved) _setFavorites(refs);
  }

  static List<T> _insert<T>(Iterable<T> items, int at, T item) {
    final out = items.toList();
    return out..insert(at.clamp(0, out.length), item);
  }

  Playlist createPlaylist(String name, [List<Song> songs = const []]) {
    final playlist = Playlist(
      id: _freshId(),
      name: name,
      songs: songs.map(SongRef.of).toList(),
    );
    _setPlaylists([..._playlists, playlist]);
    return playlist;
  }

  int _freshId() => _playlists.fold(0, (max, p) => p.id > max ? p.id : max) + 1;

  void _setPlaylists(List<Playlist> playlists) {
    _playlists = playlists;
    _changed();
  }

  void _edit(int id, Playlist Function(Playlist) edit) =>
      _setPlaylists([for (final p in _playlists) p.id == id ? edit(p) : p]);

  void _editSongs(int id, List<SongRef> Function(List<SongRef>) edit) =>
      _edit(id, (p) => p.copyWith(songs: edit(p.songs)));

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
      // A playlist made since may have taken the number.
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
    final added = songs.map(SongRef.of).toSet();
    _editSongs(id, (refs) => [...refs, ...added]);
    return () => _editSongs(
      id,
      (refs) => refs.where((r) => !added.contains(r)).toList(),
    );
  }

  VoidCallback removeFromPlaylist(int id, Set<SongRef> removed) {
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
  VoidCallback moveInPlaylist(int id, SongRef ref, SongRef? before) {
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
