import 'dart:convert';

import 'package:drift/drift.dart' show ValueSerializer;

import '../data/collections.dart';
import '../data/database.dart';
import '../data/settings.dart';
import '../data/stats.dart';
import 'library.dart';

/// Saves what a scan of the same music on another device can't find again: favorites, playlists, plays, and settings.
class Backup {
  Backup({
    required this._database,
    required this._settings,
    required this._library,
    required this._collections,
    required this._stats,
  });

  final Database _database;
  final Settings _settings;
  final Library _library;
  final Collections _collections;
  final PlayStats _stats;

  /// Names the version of the format, and tells a backup from other JSON files.
  static const _key = 'nazunaBackup';
  static const _version = 1;

  /// Text keeps the microseconds that order the favorites.
  static const _serializer = ValueSerializer.defaults(
    serializeDateTimeValuesAsString: true,
  );

  Future<String> write() async {
    await _database.settled;
    final (songs, playlists, playlistSongs, plays) = await _database
        .transaction(
          () async => (
            await _database.select(_database.songs).get(),
            await _database.select(_database.playlists).get(),
            await _database.select(_database.playlistSongs).get(),
            await _database.select(_database.plays).get(),
          ),
        );
    return jsonEncode({
      _key: _version,
      'settings': _settings.portable,
      for (final (name, rows) in [
        ('songs', songs),
        ('playlists', playlists),
        ('playlistSongs', playlistSongs),
        ('plays', plays),
      ])
        name: [for (final row in rows) row.toJson(serializer: _serializer)],
    });
  }

  /// Puts what [text] holds in the place of what is here.
  /// Changes nothing if it fails, as with a [FormatException] when it is not a backup.
  Future<void> restore(String text) async {
    final json = jsonDecode(text);
    if (json is! Map<String, Object?> || json[_key] != _version) {
      throw const FormatException('Not a backup');
    }
    final List<SongRow> songs;
    final List<PlaylistRow> playlists;
    final List<PlaylistSongRow> playlistSongs;
    final List<PlayRow> plays;
    final settings = _settings.portable;
    try {
      List<T> rows<T>(
        String name,
        T Function(Map<String, Object?>, {ValueSerializer? serializer}) read,
      ) => [
        for (final row in json[name]! as List)
          read(row as Map<String, Object?>, serializer: _serializer),
      ];
      songs = rows('songs', SongRow.fromJson);
      playlists = rows('playlists', PlaylistRow.fromJson)
        ..sort((a, b) => a.position - b.position);
      playlistSongs = rows('playlistSongs', PlaylistSongRow.fromJson)
        ..sort((a, b) => a.position - b.position);
      plays = rows('plays', PlayRow.fromJson);
      final known = {for (final song in songs) song.id};
      if (![
        ...playlistSongs.map((s) => s.songId),
        ...plays.map((p) => p.songId),
      ].every(known.contains)) {
        throw const FormatException('A song is missing');
      }
      _settings.restore(json['settings']! as Map<String, Object?>);
    } on TypeError catch (e) {
      throw FormatException('$e');
    } on ArgumentError catch (e) {
      throw FormatException('$e');
    }
    try {
      await _library.adopt(songs, (ids) async {
        await _collections.replace(
          favorites: {
            for (final song in songs) ids[song.id]!: ?song.favoritedAt,
          },
          playlists: playlists,
          songs: [
            for (final song in playlistSongs)
              song.copyWith(songId: ids[song.songId]),
          ],
        );
        await _stats.replace([
          for (final play in plays) play.copyWith(songId: ids[play.songId]),
        ]);
      });
    } on Object {
      _settings.restore(settings);
      rethrow;
    }
    await _database.settled;
    await _collections.load();
    await _stats.load();
  }
}
