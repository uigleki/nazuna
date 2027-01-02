import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/artwork.dart';
import 'package:nazuna/artwork/covers.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/model/song.dart';
import 'package:nazuna/playback/player.dart';
import 'package:path/path.dart' as p;

import '../support/app_tester.dart';
import '../support/data.dart';
import '../support/fakes.dart';
import '../support/songs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String folder;
  late Database database;
  late Library library;
  late Settings settings;
  late PlayerController player;
  late Covers covers;
  late ArtworkController artwork;

  /// Makes a player over the library of [fixtures], beside which [others] are known without files.
  Future<void> open(
    List<String> fixtures, {
    List<Song> others = const [],
  }) async {
    forgetCovers();
    folder = temporaryFolder().path;
    for (final (i, name) in fixtures.indexed) {
      copyFixture(name, p.join(folder, 'music', '$i $name'));
    }
    database = memoryDatabase();
    await database.addSongs(others);
    library = await scanned(database, p.join(folder, 'music'));
    settings = Settings();
    player = PlayerController(
      engine: FakeEngine(),
      library: library,
      settings: settings,
      stats: PlayStats(database),
      database: database,
    );
    addTearDown(player.dispose);
    covers = Covers(database, folder);
  }

  Future<void> ready() => until(() => artwork.idle && covers.idle);

  testWidgets('only the covers near the current song stay in memory', (
    tester,
  ) async {
    final images = <ui.Image>{};
    ui.Image.onCreate = images.add;
    ui.Image.onDispose = images.remove;
    addTearDown(() => ui.Image.onCreate = ui.Image.onDispose = null);
    await tester.runAsync(() async {
      final others = [for (var i = 0; i < 20; i++) song('$i')];
      await open(['song.mp3', 'song.flac'], others: others);
      await player.playSongs([...library.songs, ...others]);
      artwork = ArtworkController(covers, player, settings);
      for (var i = 0; i < others.length; i++) {
        // Some are passed before they are read
        if (i.isEven) await until(() => artwork.idle);
        await player.next();
      }
      await ready();
      await player.pause();
      await database.settled;
    });
    forgetCovers();
    // The images leave the cache only with the next frame
    await tester.pumpWidget(const SizedBox());
    final near = [
      for (final entry in player.queue.near(5)) artwork.of(entry.song)!,
    ];
    expect(images, {
      for (final artwork in near) ...[artwork.small, artwork.blurred],
    });
    artwork.dispose();
    expect(images, isEmpty);
  });

  test('the app opens in the colors it last had', () async {
    await open(const []);
    settings.coverSeed = 0xFF123456;
    artwork = ArtworkController(covers, player, settings);
    addTearDown(artwork.dispose);
    expect(artwork.colors.seed, const Color(0xFF123456));
  });

  test('a color found before is not looked for again', () async {
    await open(['song.mp3']);
    final song = library.songs.single;
    const kept = Color(0xFF123456);
    await database.keepSeed(song.cover!, kept.toARGB32());
    await player.playSongs([song]);
    artwork = ArtworkController(covers, player, settings);
    addTearDown(artwork.dispose);
    await ready();
    expect(artwork.colors.seed, kept);
  });

  test('a song that is gone leaves its album the cover', () async {
    await open(['song.mp3', 'song.mp3']);
    final [gone, there] = library.songs;
    expect(there.cover, gone.cover);
    await player.playSongs([gone, there]);
    File(gone.path).deleteSync();
    artwork = ArtworkController(covers, player, settings);
    addTearDown(artwork.dispose);
    await ready();
    expect(artwork.of(there)!.large, isNot(artwork.of(there)!.small));
    expect(artwork.of(gone)!.image, artwork.of(gone)!.small);
  });
}
