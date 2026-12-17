import 'package:flutter/foundation.dart';

import '../library/song.dart';
import 'store.dart';

/// How a song has been listened to.
@immutable
class SongStats {
  const SongStats({this.plays = 0, this.skips = 0, this.last});

  /// Null for anything but what [toJson] writes.
  static SongStats? fromJson(Object? json) => switch (json) {
    [final int plays, final int skips, final int? last] => SongStats(
      plays: plays,
      skips: skips,
      last: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
    ),
    _ => null,
  };

  final int plays;
  final int skips;

  /// When it was last played through enough to count.
  final DateTime? last;

  List<Object?> toJson() => [plays, skips, last?.millisecondsSinceEpoch];
}

/// Plays and skips, by the song's audio so they survive renames and moves.
class PlayStats extends ChangeNotifier {
  PlayStats(this._file);

  final JsonFile _file;
  Map<String, SongStats> _stats = {};

  late final _save = Debouncer(const Duration(seconds: 2), () {
    return _file.write({
      for (final MapEntry(:key, :value) in _stats.entries) key: value.toJson(),
    });
  });

  SongStats of(Song song) => _stats[song.id] ?? const SongStats();

  Future<void> load() async {
    final json = await _file.read();
    if (json is! Map) return;
    _stats = {
      for (final MapEntry(:key, :value) in json.entries)
        if ((key, SongStats.fromJson(value)) case (
          final String id,
          final stats?,
        ))
          id: stats,
    };
    notifyListeners();
  }

  void played(Song song, {DateTime? at}) {
    final old = of(song);
    _stats[song.id] = SongStats(
      plays: old.plays + 1,
      skips: old.skips,
      last: at ?? DateTime.now(),
    );
    _changed();
  }

  void skipped(Song song) {
    final old = of(song);
    _stats[song.id] = SongStats(
      plays: old.plays,
      skips: old.skips + 1,
      last: old.last,
    );
    _changed();
  }

  /// Clears every song's stats, and returns them for [restore].
  Map<String, SongStats> forget() {
    final old = _stats;
    _stats = {};
    _changed();
    return old;
  }

  void restore(Map<String, SongStats> stats) {
    _stats = {...stats, ..._stats};
    _changed();
  }

  void _changed() {
    notifyListeners();
    _save();
  }

  Future<void> flush() async {
    await _save.flush();
    await _file.settled;
  }

  /// Played songs, the latest first.
  List<Song> recent(List<Song> songs) => _sorted(
    songs,
    (s) => s.last != null,
    (a, b) => b.last!.compareTo(a.last!),
  );

  /// Played songs, the most played first.
  List<Song> most(List<Song> songs) => _sorted(
    songs,
    (s) => s.plays > 0,
    (a, b) => b.plays != a.plays
        ? b.plays.compareTo(a.plays)
        : b.last!.compareTo(a.last!),
  );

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
