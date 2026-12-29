import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../model/loudness.dart';
import '../model/repeat_mode.dart';
import '../model/song.dart';
import 'database.steps.dart';

part 'database.g.dart';

/// Songs whatever their files are called, with what the user did to them.
/// Those in use outlive their files, which may come back.
@DataClassName('SongRow')
class Songs extends Table {
  late final id = integer().autoIncrement()();

  /// Finds the song again in a file that was moved or retagged.
  late final audioId = text().unique()();

  /// 0 when unknown.
  late final durationMs = integer()();

  /// Where its sound starts, or null until it is analyzed.
  late final soundStartMs = integer().nullable()();

  /// Where its sound ends, or null when that is not known or at the end of the file.
  late final soundEndMs = integer().nullable()();
  late final addedAt = dateTime()();
  late final favoritedAt = dateTime().nullable()();
}

/// The music files found, with their tags.
/// It holds nothing that a scan can't find again.
@DataClassName('FileRow')
@TableIndex(name: 'files_song', columns: {#songId})
class Files extends Table {
  late final path = text()();
  late final songId = integer().references(Songs, #id)();
  late final size = integer()();
  late final modifiedAt = dateTime()();
  late final title = text()();
  late final artist = text()();
  late final artists = text().map(const _Strings())();
  late final album = text()();
  late final albumArtist = text()();
  late final genres = text().map(const _Strings())();
  late final languages = text().map(const _Strings())();
  late final track = integer()();
  late final disc = integer()();
  late final date = text()();
  late final trackGain = real().nullable()();
  late final trackPeak = real().nullable()();
  late final albumGain = real().nullable()();
  late final albumPeak = real().nullable()();
  late final cover = text().nullable()();
  late final search = text()();
  late final sortKey = text()();
  late final artistSort = text().nullable()();
  late final albumSort = text().nullable()();

  @override
  Set<Column> get primaryKey => {path};
}

/// The colors of the covers, which take long to find.
@DataClassName('CoverRow')
class CoverSeeds extends Table {
  /// The [Files.cover], which follows from the picture, so that another picture is another row.
  late final id = text()();

  /// The color that a theme is made from.
  late final seed = integer()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  String get tableName => 'covers';
}

@DataClassName('PlaylistRow')
class Playlists extends Table {
  late final id = integer().autoIncrement()();
  late final name = text()();
  late final position = integer()();
}

@DataClassName('PlaylistSongRow')
@TableIndex(name: 'playlist_songs_song', columns: {#songId})
class PlaylistSongs extends Table {
  late final playlistId = integer().references(
    Playlists,
    #id,
    onDelete: KeyAction.cascade,
  )();
  late final position = integer()();
  late final songId = integer().references(Songs, #id)();

  @override
  Set<Column> get primaryKey => {playlistId, position};
}

/// How a song stopped playing.
enum PlayEnding {
  /// It ran to its end.
  finished,

  /// The user went on to another song.
  skipped,

  /// Anything else, such as closing the app.
  stopped,
}

/// Every time a song was listened to, as it happened.
/// What counts as played follows from it, so that the rule can change later.
@DataClassName('PlayRow')
@TableIndex(name: 'plays_song', columns: {#songId})
class Plays extends Table {
  late final id = integer().autoIncrement()();
  late final songId = integer().references(Songs, #id)();
  late final startedAt = dateTime()();

  /// Without the pauses.
  late final listenedMs = integer()();

  late final ending = textEnum<PlayEnding>()();
}

@DataClassName('QueueSongRow')
@TableIndex(name: 'queue_songs_song', columns: {#songId})
class QueueSongs extends Table {
  late final playPosition = integer()();

  /// Where the song goes back to when shuffle is turned off.
  late final originalPosition = integer()();
  late final songId = integer().references(Songs, #id)();

  @override
  Set<Column> get primaryKey => {playPosition};
}

/// A single row.
@DataClassName('PlaybackStateRow')
class PlaybackStates extends Table {
  late final id = integer().withDefault(const Constant(0))();

  /// The [QueueSongs.playPosition] of the current song, or -1 without one.
  late final playPosition = integer()();
  late final elapsedMs = integer()();
  late final shuffle = boolean()();
  late final repeat = textEnum<RepeatMode>()();

  /// Whether the queue is the whole library.
  late final isLibrary = boolean()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  String get tableName => 'playback_state';

  @override
  List<String> get customConstraints => ['CHECK (id = 0)'];
}

class _Strings extends TypeConverter<List<String>, String> {
  const _Strings();

  @override
  List<String> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as List).cast<String>();

  @override
  String toSql(List<String> value) => jsonEncode(value);
}

@DriftDatabase(
  tables: [
    Songs,
    Files,
    CoverSeeds,
    Playlists,
    PlaylistSongs,
    Plays,
    QueueSongs,
    PlaybackStates,
  ],
)
class Database extends _$Database {
  Database(super.executor);

  Database.open()
    : super(
        driftDatabase(
          name: 'nazuna',
          native: DriftNativeOptions(
            databasePath: () async => (await file).path,
          ),
        ),
      );

  /// Where [Database.open] keeps the data.
  static Future<File> get file async {
    final directory = await getApplicationSupportDirectory();
    return File(p.join(directory.path, 'nazuna.sqlite'));
  }

  /// Renames the closed database in [file], so that the next one starts empty.
  static Future<void> setAside(File file) async {
    final now = DateTime.now().toIso8601String().substring(0, 19);
    // Windows allows no colons
    final suffix = '-${now.replaceAll(':', '-')}.sqlite';
    await file.rename(p.setExtension(file.path, suffix));
  }

  bool _isNewer = false;

  /// Whether opening it failed because a later version of the app wrote it.
  bool get isNewer => _isNewer;

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) {
      _isNewer = from > to;
      return _upgrade(m, from, to);
    },
    beforeOpen: (_) async {
      // SQLite leaves them off
      await customStatement('PRAGMA foreign_keys = ON');
      await _forgetSongs();
      await _forgetCovers();
    },
  );

  static final _upgrade = stepByStep(
    from1To2: (m, schema) => m.createTable(schema.covers),
  );

  /// Deletes the songs that have no file and that nothing else points at.
  /// Only done at the start, since undoing the removal of a folder brings its songs back.
  Future<void> _forgetSongs() {
    Expression<bool> unused(
      TableInfo<Table, Object?> table,
      GeneratedColumn<int> songId,
    ) => notExistsQuery(
      selectOnly(table)
        ..addColumns([songId])
        ..where(songId.equalsExp(songs.id)),
    );
    return (delete(songs)..where(
          (s) =>
              s.favoritedAt.isNull() &
              unused(files, files.songId) &
              unused(playlistSongs, playlistSongs.songId) &
              unused(plays, plays.songId) &
              unused(queueSongs, queueSongs.songId),
        ))
        .go();
  }

  /// Deletes the covers that no file has any more.
  Future<void> _forgetCovers() {
    final used = selectOnly(files)
      ..addColumns([files.cover])
      ..where(files.cover.isNotNull());
    return (delete(coverSeeds)..where((c) => c.id.isNotInQuery(used))).go();
  }

  /// The seed of every cover it is known for, by its ID.
  Future<Map<String, int>> get seeds async => {
    for (final row in await select(coverSeeds).get()) row.id: row.seed,
  };

  Future<void> keepSeed(String cover, int seed) =>
      into(coverSeeds).insertOnConflictUpdate(CoverRow(id: cover, seed: seed));

  /// Has the next scan read every file again.
  Future<void> forgetTags() => update(files).write(
    FilesCompanion(
      modifiedAt: Value(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
    ),
  );

  /// The audio of every song.
  Future<Set<String>> get audioIds async {
    final query = selectOnly(songs)..addColumns([songs.audioId]);
    return {for (final row in await query.get()) row.read(songs.audioId)!};
  }

  /// The covers of every file.
  Future<Set<String>> get covers async {
    final query = selectOnly(files, distinct: true)
      ..addColumns([files.cover])
      ..where(files.cover.isNotNull());
    return {for (final row in await query.get()) row.read(files.cover)!};
  }

  Future<void> _last = Future.value();

  /// Completes once every [write] so far is done.
  Future<void> get settled => _last;

  /// Runs [change] whole or not at all, after the ones before it, so that callers need not wait.
  Future<void> write(Future<void> Function() change) {
    final done = _last.then((_) => transaction(change));
    _last = done.catchError((_) {});
    return done;
  }
}

extension SongFile on FileRow {
  Song toSong(SongRow song) => Song(
    id: songId,
    audioId: song.audioId,
    path: path,
    size: size,
    modified: modifiedAt,
    title: title,
    artist: artist,
    artists: artists,
    album: album,
    albumArtist: albumArtist,
    genres: genres,
    languages: languages,
    track: track,
    disc: disc,
    date: date,
    duration: Duration(milliseconds: song.durationMs),
    loudness: Loudness(
      trackGain: trackGain,
      trackPeak: trackPeak,
      albumGain: albumGain,
      albumPeak: albumPeak,
    ),
    cover: cover,
    search: search,
    sortKey: sortKey,
    artistSort: artistSort,
    albumSort: albumSort,
    added: song.addedAt.millisecondsSinceEpoch,
  );
}

extension SongRowOf on Song {
  FileRow toRow() => FileRow(
    path: path,
    songId: id,
    size: size,
    modifiedAt: modified,
    title: title,
    artist: artist,
    artists: artists,
    album: album,
    albumArtist: albumArtist,
    genres: genres,
    languages: languages,
    track: track,
    disc: disc,
    date: date,
    trackGain: loudness.trackGain,
    trackPeak: loudness.trackPeak,
    albumGain: loudness.albumGain,
    albumPeak: loudness.albumPeak,
    cover: cover,
    search: search,
    sortKey: sortKey,
    artistSort: artistSort,
    albumSort: albumSort,
  );
}
