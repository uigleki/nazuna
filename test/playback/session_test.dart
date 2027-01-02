import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/playback/queue.dart';
import 'package:nazuna/playback/session.dart';

import '../support/data.dart';
import '../support/songs.dart';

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
  late PlayQueue queue;
  setUp(() => queue = PlayQueue()..setAll(songs));

  test('the queue and the listening are saved in one transaction', () async {
    final commits = _Commits();
    final database = Database(NativeDatabase.memory().interceptWith(commits));
    addTearDown(database.close);
    await database.addSongs(songs);
    commits.count = 0;
    await PlaybackSession(database).write(
      queue,
      const Duration(seconds: 5),
      also: PlayStats(database).saving(listen(songs.first)),
    );
    expect(commits.count, 1);
    expect(await database.select(database.playbackStates).get(), hasLength(1));
    expect(await database.select(database.plays).get(), hasLength(1));
  });

  group('a save that fails', () {
    late Database database;
    late PlaybackSession session;

    setUp(() async {
      database = memoryDatabase();
      await database.addSongs(songs);
      session = PlaybackSession(database);
    });

    Future<void> fail({Future<void> Function()? after}) => expectLater(
      session.write(
        queue,
        Duration.zero,
        also: () async {
          await after?.call();
          throw StateError('disk full');
        },
      ),
      throwsStateError,
    );

    Future<List<int>> saved() async => [
      for (final row in (await session.read())!.$2) row.songId,
    ];

    test('saves no part of it', () async {
      final stats = PlayStats(database);
      await fail(after: stats.saving(listen(songs.first)));
      expect(await session.read(), isNull);
      expect(await database.select(database.plays).get(), isEmpty);
    });

    test('is made up for by the next', () async {
      await fail();
      await session.write(queue, Duration.zero);
      expect(await saved(), [for (final s in songs) s.id]);
    });

    test('of a song heard is made up for by the next', () async {
      final stats = PlayStats(database);
      final heard = listen(songs.first);
      await fail(after: stats.saving(heard));
      await session.write(queue, Duration.zero, also: stats.saving(heard));
      expect(await database.select(database.plays).get(), hasLength(1));
    });

    test('of a changed queue is made up for by the next', () async {
      await session.write(queue, Duration.zero);
      queue.removeAt(0);
      session.changed();
      await fail();
      await session.write(queue, Duration.zero);
      expect(await saved(), [songs.last.id]);
    });
  });
}
