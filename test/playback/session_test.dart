import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/playback/queue.dart';
import 'package:nazuna/playback/session.dart';

import '../support.dart';

class _Commits extends QueryInterceptor {
  int count = 0;

  @override
  Future<void> commitTransaction(TransactionExecutor inner) {
    count++;
    return super.commitTransaction(inner);
  }
}

void main() {
  final songs = [song('a'), song('b')];

  test(
    'the place in the queue and the listening are one transaction',
    () async {
      final commits = _Commits();
      final database = Database(NativeDatabase.memory().interceptWith(commits));
      addTearDown(database.close);
      await database.addSongs(songs);
      commits.count = 0;
      final playing = listen(songs.first, seconds: 5);
      await PlaybackSession(database).write(
        PlayQueue()..setAll(songs),
        const Duration(seconds: 5),
        also: PlayStats(database).saving(playing),
      );
      expect(commits.count, 1);
      final state = await database.select(database.playbackStates).getSingle();
      expect(state.elapsedMs, 5000);
      final play = await database.select(database.plays).getSingle();
      expect(play.listenedMs, 5000);
    },
  );

  test('what a failed save lost is saved the next time', () async {
    final database = memoryDatabase();
    await database.addSongs(songs);
    final session = PlaybackSession(database);
    final stats = PlayStats(database);
    final queue = PlayQueue()..setAll(songs);
    final playing = listen(songs.first, seconds: 5);
    final save = stats.saving(playing);
    await expectLater(
      session.write(
        queue,
        Duration.zero,
        also: () async {
          await save();
          throw StateError('disk full');
        },
      ),
      throwsStateError,
    );
    expect(await session.read(), isNull);
    expect(await database.select(database.plays).get(), isEmpty);

    await session.write(queue, Duration.zero, also: stats.saving(playing));
    final (_, rows) = (await session.read())!;
    expect(rows.map((r) => r.songId), songs.map((s) => s.id));
    expect(await database.select(database.plays).get(), hasLength(1));

    session.changed();
    queue
      ..removeAt(1)
      ..removeAt(0);
    Future<void> fail() async => throw StateError('disk full');
    await expectLater(
      session.write(queue, Duration.zero, also: fail),
      throwsStateError,
    );
    await session.write(queue, Duration.zero);
    expect((await session.read())!.$2, isEmpty);
  });
}
