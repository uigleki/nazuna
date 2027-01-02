import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/model/song.dart';

import '../support/data.dart';
import '../support/songs.dart';

void main() {
  final a = song('a');
  final b = song('b');
  final c = song('c');
  late Database database;
  late PlayStats stats;

  setUp(() async {
    database = memoryDatabase();
    await database.addSongs([a, b, c]);
    stats = PlayStats(database);
  });

  Future<PlayStats> reloaded() async {
    final loaded = PlayStats(database);
    await loaded.load();
    return loaded;
  }

  (int, int) counts(PlayStats stats, Song song) =>
      (stats.of(song).plays, stats.of(song).skips);

  Listen skip(Song song) =>
      listen(song, seconds: 5, ending: PlayEnding.skipped);

  group('a song counts as played', () {
    for (final (what, length, enough) in const [
      ('half of it', Duration(minutes: 3), Duration(seconds: 90)),
      ('four minutes of a long one', Duration(hours: 1), Duration(minutes: 4)),
      ('half a minute without a length', Duration.zero, Duration(seconds: 30)),
    ]) {
      test('after $what', () {
        final listen = Listen(song('x', duration: length));
        listen.time = enough - const Duration(milliseconds: 1);
        expect(listen.played, isFalse);
        listen.time = enough;
        expect(listen.played, isTrue);
      });
    }
  });

  test('a song that goes on is counted once', () async {
    final playing = listen(a, seconds: 5);
    stats.save(playing);
    expect(counts(stats, a), (0, 0));
    stats
      ..save(playing..time = const Duration(minutes: 2))
      ..save(playing..time = const Duration(minutes: 3));
    expect(counts(stats, a), (1, 0));
    expect(counts(await reloaded(), a), (1, 0));
  });

  test('a restart keeps plays and skips', () async {
    stats
      ..save(listen(a))
      ..save(listen(a))
      ..save(skip(a));
    expect(counts(await reloaded(), a), (2, 1));
  });

  group('the songs played', () {
    setUp(
      () => stats
        ..save(listen(a))
        ..save(listen(a))
        ..save(listen(b))
        ..save(skip(b))
        ..save(skip(c)),
    );

    test('most come with the most played first', () {
      expect(stats.most([a, b, c]), [a, b]);
    });

    test('recently leave out those only skipped', () {
      expect(stats.recent([a, b, c]), unorderedEquals([a, b]));
    });

    test('less often than skipped are those skipped often', () {
      expect(stats.skippedOften([a, b, c]), [c]);
    });
  });

  group('a cleared history', () {
    test('is gone for good', () async {
      stats.save(listen(a));
      await stats.forget();
      expect(counts(stats, a), (0, 0));
      expect(counts(await reloaded(), a), (0, 0));
    });

    test('comes back with undo, beside what was played since', () async {
      stats
        ..save(listen(a))
        ..save(skip(a));
      final undo = await stats.forget();
      stats.save(listen(b));
      await undo();
      for (final stats in [stats, await reloaded()]) {
        expect(counts(stats, a), (1, 1));
        expect(counts(stats, b), (1, 0));
      }
    });

    test('counts a song playing all along once, also after undo', () async {
      final playing = listen(a, seconds: 5);
      stats.save(playing);
      final undo = await stats.forget();
      stats.save(playing..time = const Duration(minutes: 2));
      expect(counts(stats, a), (1, 0));
      await undo();
      stats.save(playing..time = const Duration(minutes: 3));
      expect(counts(stats, a), (1, 0));
      expect(counts(await reloaded(), a), (1, 0));
    });

    test('stays when that can not be saved', () async {
      stats.save(listen(a));
      await database.settled;
      await database.customStatement(
        "CREATE TRIGGER t BEFORE DELETE ON plays BEGIN SELECT RAISE(ABORT, ''); END",
      );
      await expectLater(stats.forget(), throwsA(isA<SqliteException>()));
      expect(counts(stats, a), (1, 0));
    });
  });
}
