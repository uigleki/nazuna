import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/covers.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/model/song.dart';
import 'package:path/path.dart' as p;

import '../support/app_tester.dart';
import '../support/data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the colors of covers are kept as long as a song has them', () async {
    final folder = temporaryFolder().path;
    copyFixture('song.mp3', p.join(folder, 'music/song.mp3'));
    final file = File(p.join(folder, 'data'));
    final first = Database(NativeDatabase(file));
    final songs = (await scanned(first, p.join(folder, 'music'))).songs;
    final covers = Covers(first, folder);
    await covers.findSeeds(songs);
    await until(() => covers.idle);
    await first.write(() => first.keepSeed('gone', 1));
    final found = (await first.seeds)[songs.single.cover];
    await first.close();

    final second = Database(NativeDatabase(file));
    addTearDown(second.close);
    expect(await second.seeds, {songs.single.cover: found});
  });

  test('the color of a cover is found only once', () async {
    final folder = temporaryFolder().path;
    copyFixture('song.mp3', p.join(folder, 'music/song.mp3'));
    final database = memoryDatabase();
    final songs = (await scanned(database, p.join(folder, 'music'))).songs;
    await database.keepSeed(songs.single.cover!, 1);
    final covers = Covers(database, folder);
    await covers.findSeeds(songs);
    await until(() => covers.idle);
    await database.settled;
    expect(await database.seeds, {songs.single.cover: 1});
  });

  testApp('covers around those on screen are read ahead', (tester, app) async {
    await app.startWithFiles(['song.flac', 'song.mp3', 'aac.m4a']);
    await app.artworkReady();
    await app.pumpUntil(() => app.artwork.idle && app.covers.idle);
    forgetCovers();
    final songs = app.library.songs;
    final context = tester.element(find.byType(Scaffold).first);
    app.covers.readAround(context, songs, 1, (Song song) => song, side: 40);
    await app.pumpUntil(
      () => songs.every(
        (song) => imageCache
            .statusForKey(app.covers.sized(context, song, 40))
            .keepAlive,
      ),
    );
  });
}
