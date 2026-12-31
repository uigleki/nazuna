import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Variable;
import 'package:flutter/foundation.dart';

import '../data/database.dart';
import 'queue.dart';

/// Keeps the queue, and the place in it, from one run of the app to the next.
class PlaybackSession {
  PlaybackSession(this._database);

  final Database _database;

  /// The songs and original positions last saved, or null when that is not known.
  (List<int>, List<int>)? _saved;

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
  /// Runs [also] in the same transaction, so that the disk is written once for both.
  Future<void> write(
    PlayQueue queue,
    Duration position, {
    Future<void> Function()? also,
  }) {
    var songs = const <int>[], originals = const <int>[];
    var moved = false;
    if (_moved) {
      _moved = false;
      songs = [for (final e in queue.items) e.song.id];
      originals = queue.originalPositions;
      moved =
          !listEquals(songs, _saved?.$1) || !listEquals(originals, _saved?.$2);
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
    final written = _database.write(() async {
      if (moved) {
        await _database.delete(_database.queueSongs).go();
        // One row at a time, a queue of the whole library would hold up the interface
        await _database.customInsert(
          '''
INSERT INTO queue_songs (play_position, original_position, song_id)
SELECT key, value ->> 0, value ->> 1 FROM json_each(?)''',
          variables: [
            Variable(
              jsonEncode([
                for (final (i, id) in songs.indexed) [originals[i], id],
              ]),
            ),
          ],
        );
      }
      await _database
          .into(_database.playbackStates)
          .insertOnConflictUpdate(state);
      await also?.call();
    });
    written.then<void>(
      (_) {},
      onError: (_) {
        _saved = null;
        _moved = true;
      },
    );
    return written;
  }
}
