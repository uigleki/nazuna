import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/foundation.dart';

import '../data/database.dart';
import 'queue.dart';

/// Keeps the queue, and the place in it, from one run of the app to the next.
class PlaybackSession {
  PlaybackSession(this._database);

  final Database _database;

  /// The songs and original positions last saved.
  (List<int>, List<int>) _saved = (const [], const []);

  /// Whether the queue may differ from [_saved].
  bool _moved = true;

  /// Completes once all writes so far are done.
  Future<void> get settled => _database.settled;

  /// Notes that the queue is no longer as it was saved.
  void changed() => _moved = true;

  /// What was saved last, with the songs in play order.
  Future<(PlaybackStateRow, List<QueueSongRow>)?> read() async {
    final state = await _database
        .select(_database.playbackStates)
        .getSingleOrNull();
    if (state == null) return null;
    final rows = await (_database.select(
      _database.queueSongs,
    )..orderBy([(s) => OrderingTerm(expression: s.playPosition)])).get();
    return (state, rows);
  }

  /// Saves where [queue] is, at [position] in its song, and the queue itself if it changed.
  Future<void> write(PlayQueue queue, Duration position) {
    var (songs, originals) = _saved;
    var moved = false;
    if (_moved) {
      _moved = false;
      songs = [for (final e in queue.items) e.song.id];
      originals = queue.originalPositions;
      moved =
          !listEquals(songs, _saved.$1) || !listEquals(originals, _saved.$2);
      _saved = (songs, originals);
    }
    final state = PlaybackStateRow(
      id: 0,
      playPosition: queue.index,
      elapsedMs: position.inMilliseconds,
      shuffle: queue.shuffle,
      repeat: queue.repeat,
      isLibrary: queue.isLibrary,
    );
    return _database.write(() async {
      if (moved) {
        await _database.delete(_database.queueSongs).go();
        await _database.batch(
          (batch) => batch.insertAll(_database.queueSongs, [
            for (final (i, id) in songs.indexed)
              QueueSongRow(
                playPosition: i,
                originalPosition: originals[i],
                songId: id,
              ),
          ]),
        );
      }
      await _database
          .into(_database.playbackStates)
          .insertOnConflictUpdate(state);
    });
  }
}
