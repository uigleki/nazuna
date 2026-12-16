import 'package:flutter/foundation.dart';

import '../library/song.dart';
import 'store.dart';

/// Points at a song by its audio, so it survives renames, moves, and retags.
/// The path tells copies apart and covers a file whose audio was replaced.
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

/// Favorites and playlists. Every state is immutable, so undo is putting an
/// earlier one back.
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

  /// Applies [change] and returns a function that undoes it.
  VoidCallback _change(VoidCallback change) {
    final favorites = _favorites;
    final playlists = _playlists;
    change();
    _changed();
    return () {
      _favorites = favorites;
      _playlists = playlists;
      _changed();
    };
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

  VoidCallback toggleFavorite(Song song) => _change(() {
    _favorites = {..._favorites};
    if (_favorites.remove(song.id) == null) {
      _favorites[song.id] = SongRef.of(song);
    }
  });

  Playlist createPlaylist(String name, [List<Song> songs = const []]) {
    final id = _playlists.fold(0, (max, p) => p.id > max ? p.id : max) + 1;
    final playlist = Playlist(
      id: id,
      name: name,
      songs: songs.map(SongRef.of).toList(),
    );
    _change(() => _playlists = [..._playlists, playlist]);
    return playlist;
  }

  VoidCallback _edit(int id, Playlist Function(Playlist) edit) => _change(() {
    _playlists = [for (final p in _playlists) p.id == id ? edit(p) : p];
  });

  VoidCallback renamePlaylist(int id, String name) =>
      _edit(id, (p) => p.copyWith(name: name));

  VoidCallback deletePlaylist(int id) =>
      _change(() => _playlists = _playlists.where((p) => p.id != id).toList());

  VoidCallback movePlaylist(int from, int to) => _change(() {
    _playlists = List.of(_playlists);
    _playlists.insert(to, _playlists.removeAt(from));
  });

  VoidCallback addToPlaylist(int id, List<Song> songs) => _edit(
    id,
    (p) => p.copyWith(songs: [...p.songs, ...songs.map(SongRef.of)]),
  );

  VoidCallback removeFromPlaylist(int id, SongRef ref) => _edit(
    id,
    (p) => p.copyWith(songs: p.songs.where((r) => !identical(r, ref)).toList()),
  );

  /// Moves [ref] to sit before [before], or last when that is null.
  VoidCallback moveInPlaylist(int id, SongRef ref, SongRef? before) =>
      _edit(id, (p) {
        final songs = p.songs.where((r) => !identical(r, ref)).toList();
        final at = before == null
            ? songs.length
            : songs.indexWhere((r) => identical(r, before));
        return p.copyWith(songs: songs..insert(at, ref));
      });
}
