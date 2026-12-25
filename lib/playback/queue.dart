import 'dart:math';

import '../library/song.dart';

enum RepeatMode { off, all, one }

/// A song's place in the queue.
/// The same song may hold several.
class QueueEntry {
  QueueEntry(this.song);

  Song song;
}

/// The play order.
/// Pure logic: it neither plays nor saves anything.
class PlayQueue {
  PlayQueue({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// In play order, so a shuffled queue shows what really comes next.
  List<QueueEntry> items = [];

  /// The unshuffled order, to return to.
  List<QueueEntry> _natural = [];
  int index = -1;
  bool _shuffle = false;
  RepeatMode repeat = RepeatMode.off;

  /// Whether this is the whole library, which newly found songs then join.
  bool isLibrary = false;

  /// The order of the next round, fixed early so that it can be preloaded.
  List<QueueEntry>? _nextRound;

  bool get shuffle => _shuffle;
  QueueEntry? get current =>
      index >= 0 && index < items.length ? items[index] : null;

  void setAll(
    List<Song> songs, {
    int start = 0,
    bool? shuffle,
    bool isLibrary = false,
  }) {
    _shuffle = shuffle ?? _shuffle;
    this.isLibrary = isLibrary;
    _natural = [for (final s in songs) QueueEntry(s)];
    items = List.of(_natural);
    index = items.isEmpty ? -1 : start.clamp(0, items.length - 1);
    _nextRound = null;
    if (_shuffle) _shuffleAround();
  }

  /// Puts a saved queue back, with the [originalPositions] of [songs].
  void restore(
    List<Song> songs,
    List<int> originalPositions,
    int index, {
    required bool shuffle,
    required bool isLibrary,
  }) {
    items = [for (final s in songs) QueueEntry(s)];
    final order = [for (var i = 0; i < items.length; i++) i]
      ..sort((a, b) => originalPositions[a].compareTo(originalPositions[b]));
    _natural = [for (final i in order) items[i]];
    this.index = items.isEmpty ? -1 : index.clamp(0, items.length - 1);
    _shuffle = shuffle;
    this.isLibrary = isLibrary;
    _nextRound = null;
  }

  /// Where each of [items] goes when shuffle is turned off.
  List<int> get originalPositions {
    final at = {for (final (i, e) in _natural.indexed) e: i};
    return [for (final e in items) at[e]!];
  }

  void _shuffleAround() {
    final entry = current;
    if (entry == null) return;
    final rest = items.where((e) => !identical(e, entry)).toList()
      ..shuffle(_random);
    items = [entry, ...rest];
    index = 0;
  }

  set shuffle(bool value) {
    if (value == _shuffle) return;
    _shuffle = value;
    _nextRound = null;
    if (value) {
      _shuffleAround();
    } else {
      final entry = current;
      items = List.of(_natural);
      index = entry == null ? -1 : items.indexOf(entry);
    }
  }

  List<QueueEntry> _round() {
    if (!_shuffle) return items;
    if (_nextRound != null) return _nextRound!;
    final round = List.of(items)..shuffle(_random);
    if (round.length > 1 && identical(round.first, items.last)) {
      round.add(round.removeAt(0));
    }
    return _nextRound = round;
  }

  /// What follows when the current song ends by itself.
  QueueEntry? get upcoming => repeat == RepeatMode.one ? current : following;

  /// What [skipToNext] would go to.
  QueueEntry? get following {
    if (items.isEmpty) return null;
    if (index + 1 < items.length) return items[index + 1];
    return repeat == RepeatMode.off ? null : _round().first;
  }

  /// What [skipToPrevious] would go to.
  QueueEntry? get preceding {
    if (index > 0) return items[index - 1];
    return repeat != RepeatMode.off && items.length > 1 ? items.last : null;
  }

  /// The current entry and those up to [reach] skips away, the nearest first.
  Iterable<QueueEntry> near(int reach) => {
    ?current,
    ?following,
    ?preceding,
    for (var i = 2; i <= reach; i++) ...[?_ahead(i), ?_behind(i)],
  };

  QueueEntry? _ahead(int by) {
    final past = index + by - items.length;
    if (past < 0) return items[index + by];
    return repeat == RepeatMode.off ? null : _round().elementAtOrNull(past);
  }

  QueueEntry? _behind(int by) {
    if (index >= by) return items[index - by];
    final at = items.length + index - by;
    return repeat == RepeatMode.off || at < 0 ? null : items[at];
  }

  /// Moves on as if the current song ended.
  /// Returns false at the end.
  bool advance() => repeat == RepeatMode.one ? current != null : skipToNext();

  bool skipToNext() {
    if (following == null) return false;
    if (index + 1 < items.length) {
      index++;
    } else {
      items = _round();
      _nextRound = null;
      index = 0;
    }
    return true;
  }

  bool skipToPrevious() {
    if (preceding == null) return false;
    index = index > 0 ? index - 1 : items.length - 1;
    _nextRound = null;
    return true;
  }

  void jump(int to) {
    index = to;
    _nextRound = null;
  }

  void playNext(List<Song> songs) => _insert(songs, index + 1);

  void add(List<Song> songs) => _insert(songs, items.length);

  void _insert(List<Song> songs, int at) {
    final entries = [for (final s in songs) QueueEntry(s)];
    final before = at > 0 ? items[at - 1] : null;
    items.insertAll(at, entries);
    _natural.insertAll(
      !_shuffle
          ? at
          : before == null || at == items.length - entries.length
          ? _natural.length
          : _natural.indexOf(before) + 1,
      entries,
    );
    if (index < 0 && items.isNotEmpty) index = 0;
    _nextRound = null;
  }

  /// Removes an entry.
  /// Removing the current one leaves [index] on what followed it.
  void removeAt(int at) {
    final entry = items.removeAt(at);
    _natural.remove(entry);
    if (at < index) index--;
    if (index >= items.length) index = items.length - 1;
    _nextRound = null;
  }

  /// Puts a removed [entry] back at [at].
  void putBack(QueueEntry entry, int at) {
    at = at.clamp(0, items.length);
    final before = at > 0 ? items[at - 1] : null;
    items.insert(at, entry);
    _natural.insert(
      !_shuffle || before == null ? at : _natural.indexOf(before) + 1,
      entry,
    );
    if (index < 0) {
      index = 0;
    } else if (at <= index) {
      index++;
    }
    _nextRound = null;
  }

  void move(int from, int to) {
    final entry = current;
    items.insert(to, items.removeAt(from));
    if (!_shuffle) _natural = List.of(items);
    if (entry != null) index = items.indexOf(entry);
    _nextRound = null;
  }

  /// Follows a library change that brought [fresh] songs.
  /// [resolve] returns the current version of a song, or null when its file is gone.
  /// The current song stays either way.
  void sync(Song? Function(Song) resolve, List<Song> fresh) {
    final entry = current;
    final gone = <QueueEntry>{};
    for (final e in items) {
      final song = resolve(e.song);
      if (song != null) {
        e.song = song;
      } else if (!identical(e, entry)) {
        gone.add(e);
      }
    }
    if (gone.isNotEmpty) {
      items = items.where((e) => !gone.contains(e)).toList();
      _natural = _natural.where((e) => !gone.contains(e)).toList();
      _nextRound = null;
    }
    if (entry != null) index = items.indexOf(entry);
    if (!isLibrary || items.isEmpty) return;
    final have = {for (final e in items) e.song.path};
    for (final song in fresh) {
      if (have.contains(song.path)) continue;
      final added = QueueEntry(song);
      _natural.add(added);
      items.insert(
        _shuffle
            ? index + 1 + _random.nextInt(items.length - index)
            : items.length,
        added,
      );
      _nextRound = null;
    }
  }
}
