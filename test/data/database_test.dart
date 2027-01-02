import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/playback/queue.dart';
import 'package:nazuna/playback/session.dart';
import 'package:path/path.dart' as p;

import '../support/data.dart';
import '../support/songs.dart';

void main() {
  late File file;
  setUp(() => file = File('${temporaryFolder().path}/nazuna.sqlite'));

  Future<Database> open() async {
    final database = Database(NativeDatabase(file));
    addTearDown(database.close);
    return database;
  }

  /// Leaves a database with a playlist in [file].
  Future<void> fill({int? version}) async {
    final database = await open();
    Collections(database).createPlaylist('kept');
    await database.settled;
    if (version != null) {
      await database.customStatement('PRAGMA user_version = $version');
    }
    await database.close();
  }

  Future<List<String>> playlists(Database database) async => [
    for (final row in await database.select(database.playlists).get()) row.name,
  ];

  test('data of a later version is told from damaged data', () async {
    await fill(version: 99);
    final newer = await open();
    await expectLater(playlists(newer), throwsStateError);
    expect(newer.isNewer, isTrue);
  });

  test('damaged data is told from that of a later version', () async {
    file.writeAsStringSync('damaged' * 1000);
    final damaged = await open();
    await expectLater(playlists(damaged), throwsA(isA<SqliteException>()));
    expect(damaged.isNewer, isFalse);
  });

  test('starting over keeps the old data under another name', () async {
    await fill(version: 99);
    final before = file.readAsBytesSync();
    final newer = await open();
    await expectLater(playlists(newer), throwsStateError);
    await newer.close();

    await Database.setAside(file);
    expect(await playlists(await open()), isEmpty);
    final kept = file.parent.listSync().cast<File>().singleWhere(
      (f) => !p.equals(f.path, file.path),
    );
    expect(kept.path, endsWith('.sqlite'));
    expect(kept.readAsBytesSync(), before);
  });

  test('only songs that something points at outlast their files', () async {
    final [plain, favorite, listed, played, queued, filed] = [
      for (final name in ['plain', 'favorite', 'listed', 'played', 'q', 'f'])
        song(name),
    ];
    final first = await open();
    await first.addSongs([plain, favorite, listed, played, queued]);
    await first.addFiles([filed]);
    Collections(first)
      ..toggleFavorite(favorite)
      ..createPlaylist('Mix', [listed]);
    PlayStats(first).save(listen(played));
    await PlaybackSession(first)
        .write(PlayQueue()..setAll([queued]), Duration.zero);
    await first.close();

    final second = await open();
    final left = await second.select(second.songs).get();
    expect(
      {for (final song in left) song.id},
      {
        for (final song in [favorite, listed, played, queued, filed]) song.id,
      },
    );
  });
}
