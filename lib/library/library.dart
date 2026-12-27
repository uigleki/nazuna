import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:drift/drift.dart' show DoUpdate, InsertMode, Value;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/collections.dart';
import '../data/database.dart';
import '../data/debouncer.dart';
import '../model/song.dart';
import 'analysis.dart';
import 'scanner.dart';
import 'song_group.dart';

/// The music permission was refused.
class NoPermission implements Exception {
  const NoPermission();
}

/// Where the files to scan come from on this platform.
abstract interface class MusicSource {
  Future<ScanRequest> request(Map<String, Song> known);

  /// Changes not covered by watching the scanned directories.
  Stream<void> get changes;
}

class Library extends ChangeNotifier {
  Library(
    this._database,
    this._source, {
    Duration quiet = const Duration(milliseconds: 700),
  }) {
    _rescan = Debouncer(quiet, scanNow);
  }

  final Database _database;
  final MusicSource _source;

  /// Everything scanned, including songs too short to show.
  Map<String, Song> _scanned = const {};
  Duration _shortest = Duration.zero;
  List<Song> _songs = const [];
  Map<int, Song> _byId = const {};

  /// Every song by its audio, with those whose files are gone.
  final _identities = <String, _Identity>{};
  int _lastId = Song.unidentified;

  /// The songs opened from outside the folders, which play without being listed.
  final _opened = <int, Song>{};

  /// By song, for those analyzed.
  final _sounds = <int, Sound>{};
  bool _ready = false;
  bool _scanning = false;
  bool _again = false;
  final _scans = StreamController<void>.broadcast();
  Object? _error;
  List<SongGroup>? _artists;
  List<SongGroup>? _albums;
  List<SongGroup>? _folders;
  List<SongGroup>? _genres;
  final _watches = <String, StreamSubscription<void>>{};
  StreamSubscription<void>? _changes;

  /// Scans once the folders have been quiet for a while.
  late final Debouncer _rescan;

  /// Sorted by title.
  List<Song> get songs => _songs;

  /// False until the first scan or a cached library is available.
  bool get ready => _ready;
  bool get scanning => _scanning;
  Object? get error => _error;

  /// Songs shorter than this are left out.
  /// Those of unknown length stay.
  set shortest(Duration value) {
    if (value == _shortest) return;
    _shortest = value;
    _set(_scanned.values.toList());
    notifyListeners();
  }

  /// Finds hidden songs as well, which a queue or a playlist keeps.
  Song? byId(int id) => _byId[id] ?? _opened[id];

  /// The songs a playlist holds, without the ones that are gone.
  List<(PlaylistEntry, Song)> resolve(List<PlaylistEntry> refs) => [
    for (final ref in refs)
      if (byId(ref.songId) case final song?) (ref, song),
  ];

  /// What [song] is now, from the same file if that still holds it.
  Song? latest(Song song) {
    final there = _scanned[song.path];
    return there?.id == song.id ? there : byId(song.id);
  }

  /// The song in [file], hidden ones included, or null if there is none.
  /// Without its path, only a scan can find one that is too new to be known yet, once there is the permission to see any.
  Future<Song?> find(OpenedFile file) async {
    Song? known() => _scanned.values.where(file.matches).firstOrNull;
    if (file.path case final path?) return known() ?? await _open(path);
    if (_scanning && known() == null) await _scans.stream.first;
    // The scan that ran may have passed the folder before the file was there
    if (known() == null) await scanNow();
    while (_error is NoPermission) {
      await _scans.stream.first;
    }
    return known();
  }

  Future<Song?> _open(String path) async {
    if (!audioExtensions.contains(p.extension(path).toLowerCase())) return null;
    final song = await _read(path);
    if (song == null) return null;
    final now = DateTime.now().toUtc();
    var identity = _identities[song.audioId];
    if (identity == null) {
      identity = _identities[song.audioId] = _Identity(
        ++_lastId,
        now.millisecondsSinceEpoch,
        song.duration,
      );
      final row = _newRow(song, identity.id, now);
      unawaited(
        _database.write(() => _database.into(_database.songs).insert(row)),
      );
    } else if (_correct(identity, song)) {
      final length = Value(song.duration.inMilliseconds);
      unawaited(
        _database.write(
          () =>
              (_database.update(_database.songs)
                    ..where((s) => s.audioId.equals(song.audioId)))
                  .write(SongsCompanion(durationMs: length)),
        ),
      );
    }
    final id = identity.id;
    return _opened[id] = song.identified(
      id: id,
      added: identity.added,
      duration: identity.duration,
    );
  }

  static Future<Song?> _read(String path) => Isolate.run(() => readSong(path));

  /// Takes over the length of [song], read again by a version that may know better, unless the analysis found the true one.
  /// Returns whether it changed.
  bool _correct(_Identity identity, Song song) {
    if (song.duration == Duration.zero ||
        song.duration == identity.duration ||
        _sounds.containsKey(identity.id)) {
      return false;
    }
    identity.duration = song.duration;
    return true;
  }

  static SongsCompanion _newRow(Song song, int id, DateTime added) =>
      SongsCompanion.insert(
        id: Value(id),
        audioId: song.audioId,
        durationMs: song.duration.inMilliseconds,
        addedAt: added,
      );

  /// Where the sound of [song] is, or null until it is analyzed.
  Sound? soundOf(Song song) => _sounds[song.id];

  /// Takes what the analysis of [song] found, which includes its true [length].
  void setAnalyzed(Song song, Sound sound, Duration length) {
    // The file may hold other audio by now
    final identity = _identities[song.audioId];
    if (identity?.id != song.id) return;
    _sounds[song.id] = sound;
    // Decoding and resampling move the end by a few milliseconds, while a guess from the bitrate is off by seconds.
    final wrong = (length - song.duration).abs() > const Duration(seconds: 1);
    if (wrong) {
      identity!.duration = length;
      _set([
        for (final s in _scanned.values)
          s.id == song.id
              ? s.identified(id: s.id, added: s.added, duration: length)
              : s,
      ]);
      if (_opened[song.id] case final opened?) {
        _opened[song.id] = opened.identified(
          id: opened.id,
          added: opened.added,
          duration: length,
        );
      }
      notifyListeners();
    }
    _database.write(
      () =>
          (_database.update(
            _database.songs,
          )..where((s) => s.id.equals(song.id))).write(
            SongsCompanion(
              durationMs: wrong
                  ? Value(length.inMilliseconds)
                  : const Value.absent(),
              soundStartMs: Value(sound.start.inMilliseconds),
              soundEndMs: Value(sound.end?.inMilliseconds),
            ),
          ),
    );
  }

  /// Takes in [songs] from a backup, with when they were added.
  /// Saves them together with what [rest] writes, which gets the ids here by the ones there, or changes nothing.
  Future<void> adopt(
    List<SongRow> songs,
    Future<void> Function(Map<int, int> ids) rest,
  ) async {
    final ids = <int, int>{};
    final rows = <SongRow>[];
    final fresh = <SongRow>[];
    for (final song in songs) {
      // Known at once, so that a scan meanwhile gives it no other id
      final known = _identities[song.audioId];
      final row = song.copyWith(
        id: known?.id ?? ++_lastId,
        favoritedAt: const Value(null),
      );
      ids[song.id] = row.id;
      rows.add(row);
      if (known != null) continue;
      fresh.add(row);
      _identities[song.audioId] = _Identity(
        row.id,
        row.addedAt.millisecondsSinceEpoch,
        Duration(milliseconds: row.durationMs),
      );
    }
    try {
      await _database.write(() async {
        await _database.batch((batch) {
          for (final row in rows) {
            batch.insert(
              _database.songs,
              row,
              onConflict: DoUpdate(
                (_) => SongsCompanion(addedAt: Value(row.addedAt)),
              ),
            );
          }
        });
        await rest(ids);
      });
    } on Object {
      for (final row in fresh) {
        _identities.remove(row.audioId);
      }
      rethrow;
    }
    fresh.forEach(_keepSound);
    for (final row in rows) {
      _identities[row.audioId]?.added = row.addedAt.millisecondsSinceEpoch;
    }
    _set([
      for (final song in _scanned.values)
        if (_identities[song.audioId] case final identity?)
          song.identified(
            id: identity.id,
            added: identity.added,
            duration: identity.duration,
          ),
    ]);
    notifyListeners();
  }

  void _keepSound(SongRow song) {
    if (song.soundStartMs case final start?) {
      _sounds[song.id] = (
        start: Duration(milliseconds: start),
        end: switch (song.soundEndMs) {
          final end? => Duration(milliseconds: end),
          null => null,
        },
      );
    }
  }

  Future<void> start() async {
    final songs = {
      for (final s in await _database.select(_database.songs).get()) s.id: s,
    };
    for (final MapEntry(key: id, value: song) in songs.entries) {
      _identities[song.audioId] = _Identity(
        id,
        song.addedAt.millisecondsSinceEpoch,
        Duration(milliseconds: song.durationMs),
      );
      _lastId = math.max(_lastId, id);
      _keepSound(song);
    }
    final files = await _database.select(_database.files).get();
    if (files.isNotEmpty) {
      _set([
        for (final file in files)
          if (songs[file.songId]! case final song) file.toSong(song),
      ]);
      _ready = true;
      notifyListeners();
    }
    _changes = _source.changes.listen((_) => _rescan());
    await scanNow();
  }

  void rescanSoon() => _rescan();

  Future<void> scanNow() async {
    if (_scanning) {
      _again = true;
      return;
    }
    _scanning = true;
    final known = _scanned.isNotEmpty;
    notifyListeners();
    try {
      final request = await _source.request(_scanned);
      final now = DateTime.now().millisecondsSinceEpoch;
      if (_error != null) {
        _error = null;
        _ready = known;
        notifyListeners();
      }
      await for (final result in scan(request)) {
        // A partial rescan would make known songs vanish for a moment.
        if (!result.done && known) continue;
        final changed = _take(result.songs, now, all: result.done);
        if (result.done) {
          _ready = true;
          _watch(result.directories);
        }
        if (changed || result.done) notifyListeners();
      }
    } on Exception catch (e) {
      _error = e;
      _ready = true;
    } finally {
      _scanning = false;
      _scans.add(null);
      notifyListeners();
    }
    if (_again) {
      _again = false;
      _rescan();
    }
  }

  /// Takes over what a scan [found], and returns whether anything changed.
  /// Unless it found [all], other files may still turn up.
  bool _take(List<Song> found, int now, {required bool all}) {
    final heard = {for (final s in found) s.audioId};
    final added = <SongsCompanion>[];
    final replaced = <int, Song>{};
    final corrected = <int, Duration>{};
    final songs = <Song>[];
    for (final song in found) {
      if (song.id != Song.unidentified) {
        // The analysis or a backup may have changed these since the scan began
        final identity = _identities[song.audioId];
        final duration = identity?.duration ?? song.duration;
        final since = identity?.added ?? song.added;
        songs.add(
          duration == song.duration && since == song.added
              ? song
              : song.identified(id: song.id, added: since, duration: duration),
        );
        continue;
      }
      var identity = _identities[song.audioId];
      if (identity == null) {
        // New audio in place of the old is still the same song, unless the old has only moved.
        final before = _scanned[song.path];
        if (before != null && !heard.contains(before.audioId)) {
          identity = _identities.remove(before.audioId);
        }
        if (identity != null) {
          replaced[identity.id] = song;
          _sounds.remove(identity.id);
          identity.duration = song.duration;
        } else {
          identity = _Identity(++_lastId, now, song.duration);
          added.add(
            _newRow(
              song,
              identity.id,
              DateTime.fromMillisecondsSinceEpoch(now, isUtc: true),
            ),
          );
        }
        _identities[song.audioId] = identity;
      } else if (_correct(identity, song)) {
        corrected[identity.id] = song.duration;
      }
      songs.add(
        song.identified(
          id: identity.id,
          added: identity.added,
          duration: identity.duration,
        ),
      );
    }
    final changed = [
      for (final song in songs)
        if (_scanned[song.path]?.version != song.version) song.toRow(),
    ];
    final paths = {for (final s in songs) s.path};
    final gone = [
      if (all)
        for (final path in _scanned.keys)
          if (!paths.contains(path)) path,
    ];
    if (changed.isEmpty && gone.isEmpty) return false;
    _set(songs);
    _database.write(
      () => _database.batch((batch) {
        for (final MapEntry(key: id, value: song) in replaced.entries) {
          batch.update(
            _database.songs,
            SongsCompanion(
              audioId: Value(song.audioId),
              durationMs: Value(song.duration.inMilliseconds),
              soundStartMs: const Value(null),
              soundEndMs: const Value(null),
            ),
            where: (s) => s.id.equals(id),
          );
        }
        for (final MapEntry(key: id, value: length) in corrected.entries) {
          batch.update(
            _database.songs,
            SongsCompanion(durationMs: Value(length.inMilliseconds)),
            where: (s) => s.id.equals(id),
          );
        }
        batch
          ..insertAll(_database.songs, added)
          ..insertAll(
            _database.files,
            changed,
            mode: InsertMode.insertOrReplace,
          );
        for (final path in gone) {
          batch.deleteWhere(_database.files, (f) => f.path.equals(path));
        }
      }),
    );
    return true;
  }

  void _set(List<Song> songs) {
    final all = List.of(songs)..sort(_byTitle);
    _scanned = {for (final s in all) s.path: s};
    _byId = {for (final s in all.reversed) s.id: s};
    _songs = [
      for (final s in all)
        if (s.duration == Duration.zero || s.duration >= _shortest) s,
    ];
    _artists = _albums = _folders = _genres = null;
  }

  static int _byTitle(Song a, Song b) {
    final order = a.sortKey.compareTo(b.sortKey);
    return order != 0 ? order : a.path.compareTo(b.path);
  }

  /// Oldest album first, then each album in its own order.
  /// Songs without a date or an album come last.
  static int _byRelease(Song a, Song b) {
    final years = (yearOf(a.date) ?? 9999).compareTo(yearOf(b.date) ?? 9999);
    if (years != 0) return years;
    if (a.album.isEmpty != b.album.isEmpty) return a.album.isEmpty ? 1 : -1;
    final albums = a.album.compareTo(b.album);
    return albums != 0 ? albums : _byTrack(a, b);
  }

  static int _byTrack(Song a, Song b) {
    if (a.disc != b.disc) return a.disc - b.disc;
    if (a.track != b.track) return a.track - b.track;
    return _byTitle(a, b);
  }

  void _watch(List<String> directories) {
    final wanted = directories.toSet();
    // Files may have arrived between the scan and the watch
    if (!_watches.keys.toSet().containsAll(wanted)) _rescan();
    _watches.removeWhere((path, subscription) {
      if (wanted.contains(path)) return false;
      subscription.cancel();
      return true;
    });
    for (final path in wanted) {
      // Renewed each time, because a replaced symlink keeps its path but leaves the old watch on the directory it used to name.
      _watches[path]?.cancel();
      var heard = false;
      _watches[path] = Directory(path)
          .watch(recursive: Platform.isWindows)
          .where((e) => e is! FileSystemModifyEvent || e.contentChanged)
          .listen(
            (_) {
              heard = true;
              _rescan();
            },
            onError: (Object _) {
              // Windows ends a watch that more changes reach than it can hold.
              // One that never worked, as on some network shares, would fail again after every scan.
              if (!Platform.isWindows || !heard) return;
              _watches.remove(path);
              _rescan();
            },
            cancelOnError: true,
          );
    }
  }

  List<SongGroup> get artists => _artists ??= _group(
    (s) => [for (final a in s.artists) (a, a)],
    order: _byRelease,
    // The tag covers everyone on the song at once
    sortName: (s) => s.artists.length == 1 ? s.artistSort : null,
  );

  List<SongGroup> get albums => _albums ??= _group(
    (s) => s.album.isEmpty ? const [] : [(s.albumKey, s.album)],
    order: _byTrack,
    sortName: (s) => s.albumSort,
  );

  List<SongGroup> get folders =>
      _folders ??= _group((s) => [(s.folder, p.basename(s.folder))]);

  List<SongGroup> get genres =>
      _genres ??= _group((s) => [for (final g in s.genres) (g, g)]);

  SongGroup? artist(String name) =>
      artists.where((g) => g.name == name).firstOrNull;
  SongGroup? album((String, String) key) =>
      albums.where((g) => g.songs.first.albumKey == key).firstOrNull;
  SongGroup? folder(String path) =>
      folders.where((g) => g.songs.first.folder == path).firstOrNull;
  List<Song> genre(String name) =>
      _songs.where((s) => s.genres.contains(name)).toList();

  List<SongGroup> _group<K>(
    Iterable<(K, String)> Function(Song) keys, {
    int Function(Song, Song)? order,
    String? Function(Song)? sortName,
  }) {
    final names = <K, String>{};
    final groups = <K, List<Song>>{};
    for (final song in _songs) {
      for (final (key, name) in keys(song)) {
        names[key] = name;
        (groups[key] ??= []).add(song);
      }
    }
    return [
      for (final MapEntry(:key, value: songs) in groups.entries)
        SongGroup(
          names[key]!,
          order == null ? songs : (songs..sort(order)),
          sortName: sortName == null
              ? null
              : songs.map(sortName).nonNulls.firstOrNull,
        ),
    ]..sort((a, b) => a.sortKey.compareTo(b.sortKey));
  }

  @override
  void dispose() {
    _changes?.cancel();
    _rescan.cancel();
    for (final watch in _watches.values) {
      watch.cancel();
    }
    super.dispose();
  }
}

/// A song as the library knows it, whatever its files are.
class _Identity {
  _Identity(this.id, this.added, this.duration);

  final int id;
  int added;

  /// The true length, once the audio is decoded.
  Duration duration;
}
