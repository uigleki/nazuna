import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../model/song.dart';
import 'database.dart';

/// How a song has been listened to.
@immutable
class SongStats {
  const SongStats({this.plays = 0, this.skips = 0, this.last});

  final int plays;
  final int skips;

  /// When it was last played through enough to count.
  final DateTime? last;
}

/// One time a song is listened to.
class Listen {
  Listen(this.song);

  final Song song;

  /// Null until it is saved, as a song may wait paused before it is heard.
  DateTime? _startedAt;
  Duration time = Duration.zero;
  PlayEnding ending = PlayEnding.stopped;

  /// Its row, once it is saved.
  int? _id;

  /// What it already adds to the stats.
  bool _played = false;
  bool _skipped = false;

  static const _longest = Duration(minutes: 4);
  static const _unknown = Duration(seconds: 30);

  /// Whether it counts as a play: half the song, or four minutes of a long one, as on Last.fm.
  bool get played => _isPlay(time);

  bool _isPlay(Duration time) {
    final half = song.duration ~/ 2;
    return time >=
        (half == Duration.zero
            ? _unknown
            : half > _longest
            ? _longest
            : half);
  }
}

/// Plays and skips.
class PlayStats extends ChangeNotifier {
  PlayStats(this._database);

  final Database _database;

  /// By song.
  Map<int, SongStats> _stats = {};

  /// The one saved last, which may go on.
  Listen? _latest;

  SongStats of(Song song) => _stats[song.id] ?? const SongStats();

  Future<Map<int, SongStats>> _read() async {
    final rows = await _database
        .customSelect(
          '''
SELECT song_id, SUM(played) AS plays, SUM(NOT played AND ending = ?) AS skips,
  MAX(CASE WHEN played THEN started_at END) AS last
FROM (
  SELECT song_id, started_at, ending, listened_ms >= CASE duration_ms
    WHEN 0 THEN ? ELSE MIN(duration_ms / 2, ?) END AS played
  FROM plays JOIN songs ON songs.id = song_id
)
GROUP BY song_id''',
          variables: [
            Variable(PlayEnding.skipped.name),
            Variable(Listen._unknown.inMilliseconds),
            Variable(Listen._longest.inMilliseconds),
          ],
        )
        .get();
    return {
      for (final row in rows)
        row.read('song_id'): SongStats(
          plays: row.read('plays'),
          skips: row.read('skips'),
          last: row.read<DateTime?>('last')?.toLocal(),
        ),
    };
  }

  /// Saves [listen] as it is so far.
  void save(Listen listen) => _database.write(saving(listen));

  /// Counts [listen] as it is so far, and returns what saves it, to run last inside a [Database.write].
  Future<void> Function() saving(Listen listen) {
    _latest = listen;
    final startedAt = listen._startedAt ??= DateTime.now().subtract(
      listen.time,
    );
    final played = listen.played;
    final skipped = !played && listen.ending == PlayEnding.skipped;
    if (played != listen._played || skipped != listen._skipped) {
      final old = of(listen.song);
      _stats[listen.song.id] = SongStats(
        plays: old.plays + (played && !listen._played ? 1 : 0),
        skips: old.skips + (skipped && !listen._skipped ? 1 : 0),
        last: played ? startedAt : old.last,
      );
      listen
        .._played = played
        .._skipped = skipped;
      notifyListeners();
    }
    final row = PlaysCompanion.insert(
      songId: listen.song.id,
      startedAt: startedAt.toUtc(),
      listenedMs: listen.time.inMilliseconds,
      ending: listen.ending,
    );
    return () async {
      final plays = _database.into(_database.plays);
      if (listen._id case final id?) {
        await plays.insertOnConflictUpdate(row.copyWith(id: Value(id)));
      } else {
        listen._id = await plays.insert(row);
      }
    };
  }

  /// Clears every song's history, and returns a function that brings it back.
  /// Throws and keeps the history if that can't be saved.
  Future<Future<void> Function()> forget() async {
    final plays = _database.plays;
    var old = const <PlayRow>[];
    _stats = {};
    _latest
      ?.._played = false
      .._skipped = false;
    notifyListeners();
    try {
      await _database.write(() async {
        old = await _database.select(plays).get();
        await _database.delete(plays).go();
      });
    } on Object {
      await load();
      rethrow;
    }
    return () async {
      await _database.write(
        () => _database.batch(
          // The song playing has been saved again since
          (batch) =>
              batch.insertAll(plays, old, mode: InsertMode.insertOrIgnore),
        ),
      );
      await load();
    };
  }

  /// Replaces every saved play with [plays], for a backup.
  /// Runs inside a [Database.write], and needs a [load] after it.
  Future<void> replace(List<PlayRow> plays) async {
    await _database.batch(
      (batch) => batch
        ..deleteAll(_database.plays)
        ..insertAll(_database.plays, [
          for (final play in plays)
            play.toCompanion(false).copyWith(id: const Value.absent()),
        ]),
    );
    // The song playing may be in the backup, under another number
    if (_latest case final listen?) listen._id = (await _rowOf(listen))?.id;
  }

  /// Loads what is saved, also while a song plays.
  Future<void> load() async {
    await _database.settled;
    final listen = _latest;
    final (stats, row) = await _database.transaction(
      () async => (await _read(), listen == null ? null : await _rowOf(listen)),
    );
    _stats = stats;
    if (listen != null) {
      final played =
          row != null && listen._isPlay(Duration(milliseconds: row.listenedMs));
      listen
        .._played = played
        .._skipped = !played && row?.ending == PlayEnding.skipped;
    }
    notifyListeners();
  }

  Future<PlayRow?> _rowOf(Listen listen) =>
      (_database.select(_database.plays)
            ..where(
              (p) =>
                  p.songId.equals(listen.song.id) &
                  p.startedAt.equals(listen._startedAt!.toUtc()),
            )
            ..limit(1))
          .getSingleOrNull();

  /// How many songs [recent] and [most] go down to.
  static const _listed = 100;

  /// How many songs [recent] or [most], and [skippedOften], would give.
  ({int played, int skipped}) count(List<Song> songs) {
    var played = 0, skipped = 0;
    for (final song in songs) {
      final s = of(song);
      if (s.plays > 0) played++;
      if (s.skips > s.plays) skipped++;
    }
    return (played: math.min(played, _listed), skipped: skipped);
  }

  /// Played songs, the latest first.
  List<Song> recent(List<Song> songs) => _sorted(
    songs,
    (s) => s.last != null,
    (a, b) => b.last!.compareTo(a.last!),
  ).take(_listed).toList();

  /// Played songs, the most played first.
  List<Song> most(List<Song> songs) => _sorted(
    songs,
    (s) => s.plays > 0,
    (a, b) => b.plays != a.plays
        ? b.plays.compareTo(a.plays)
        : b.last!.compareTo(a.last!),
  ).take(_listed).toList();

  /// Songs skipped more often than played through, the most skipped first.
  List<Song> skippedOften(List<Song> songs) => _sorted(
    songs,
    (s) => s.skips > s.plays,
    (a, b) => (b.skips - b.plays).compareTo(a.skips - a.plays),
  );

  List<Song> _sorted(
    List<Song> songs,
    bool Function(SongStats) keep,
    int Function(SongStats, SongStats) compare,
  ) {
    final kept = [
      for (final song in songs)
        if (_stats[song.id] case final s? when keep(s)) (song, s),
    ]..sort((a, b) => compare(a.$2, b.$2));
    return [for (final (song, _) in kept) song];
  }
}
