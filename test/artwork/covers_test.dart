import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/artwork.dart';
import 'package:nazuna/artwork/colors.dart';
import 'package:nazuna/artwork/covers.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/playback/player.dart';

import '../support.dart';

void main() {
  testWidgets('artwork is let go of once the queue is past it', (tester) async {
    final open = <ui.Image>{};
    ui.Image.onCreate = open.add;
    ui.Image.onDispose = open.remove;
    addTearDown(() => ui.Image.onCreate = ui.Image.onDispose = null);
    late final PlayerController player;
    late final ArtworkController artwork;
    await tester.runAsync(() async {
      final temp = temporaryFolder();
      final music = Directory('${temp.path}/music')..createSync();
      for (final name in ['song.mp3', 'song.flac']) {
        File('test/fixtures/$name').copySync('${music.path}/$name');
      }
      final database = memoryDatabase();
      final uncovered = [for (var i = 0; i < 20; i++) song('$i')];
      await database.addSongs(uncovered);
      final library = Library(database, FolderSource(music.path));
      addTearDown(library.dispose);
      await library.start();
      final settings = Settings();
      player = PlayerController(
        engine: FakeEngine(),
        library: library,
        settings: settings,
        stats: PlayStats(database),
        database: database,
      );
      await player.playSongs([...library.songs, ...uncovered]);
      final covers = Covers(database, temp.path);
      artwork = ArtworkController(covers, player, settings);
      for (var i = 0; i < 20; i++) {
        // Some are passed before they are read
        if (i.isEven) await until(() => artwork.idle);
        await player.next();
      }
      await until(() => artwork.idle && covers.idle);
      await player.pause();
      await database.settled;
    });
    addTearDown(player.dispose);
    imageCache
      ..clear()
      ..clearLiveImages();
    // The images leave the cache only with the next frame
    await tester.pumpWidget(const SizedBox());
    final near = [
      for (final entry in player.queue.near(5)) artwork.of(entry.song)!,
    ];
    expect(open, {
      for (final artwork in near) ...[artwork.small, artwork.blurred],
    });
    artwork.dispose();
    expect(open, isEmpty);
  });

  test('a cover seeds the theme with its own color', () async {
    const teal = Color(0xFF009688);
    final pixels = ByteData.sublistView(
      Uint8List.fromList([
        for (var i = 0; i < 300; i++) ...[255, 255, 255, 255],
        for (var i = 0; i < 200; i++) ...[0x00, 0x96, 0x88, 255],
      ]),
    );
    expect(Color(await seedOf(pixels)), teal);
  });

  test('a cover without color stays without', () async {
    final pixels = ByteData.sublistView(
      Uint8List.fromList([
        for (var i = 0; i < 256; i++) ...[i, i, i, 255],
      ]),
    );
    final colors = CoverColors.found(await seedOf(pixels));
    for (final brightness in Brightness.values) {
      final scheme = colors.scheme(brightness);
      expect(scheme.primary, neutralScheme(brightness).primary);
      for (final color in [scheme.primary, scheme.secondaryContainer]) {
        expect(HSLColor.fromColor(color).saturation, closeTo(0, 0.01));
      }
    }
  });

  test('a cover colors only what stands out', () {
    for (final brightness in Brightness.values) {
      final cover = CoverColors(Colors.red).scheme(brightness);
      final neutral = neutralScheme(brightness);
      expect(cover.primary, isNot(neutral.primary));
      expect(
        cover,
        neutral.copyWith(
          primary: cover.primary,
          primaryContainer: cover.primaryContainer,
          secondaryContainer: cover.secondaryContainer,
          inversePrimary: cover.inversePrimary,
        ),
      );
    }
  });

  group('the colors of a cover', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late Directory temp;
    late File file;
    setUp(() {
      temp = temporaryFolder();
      file = File('${temp.path}/data');
      final music = Directory('${temp.path}/music')..createSync();
      File('test/fixtures/song.mp3').copySync('${music.path}/song.mp3');
    });

    Future<Library> scan(Database database) async {
      final library = Library(database, FolderSource('${temp.path}/music'));
      addTearDown(library.dispose);
      await library.start();
      return library;
    }

    test('are kept as long as a file has it', () async {
      final first = Database(NativeDatabase(file));
      final songs = (await scan(first)).songs;
      final covers = Covers(first, temp.path);
      await covers.findSeeds(songs);
      await until(() => covers.idle);
      await first.write(() => first.keepSeed('gone', 1));
      final seeds = await first.seeds;
      expect(seeds.keys, {songs.single.cover, 'gone'});
      await first.close();

      final second = Database(NativeDatabase(file));
      addTearDown(second.close);
      expect(await second.seeds, seeds..remove('gone'));
    });

    test('are not looked for again', () async {
      final database = memoryDatabase();
      final library = await scan(database);
      final song = library.songs.single;
      const kept = Color(0xFF123456);
      await database.keepSeed(song.cover!, kept.toARGB32());
      final settings = Settings();
      final player = PlayerController(
        engine: FakeEngine(),
        library: library,
        settings: settings,
        stats: PlayStats(database),
        database: database,
      );
      addTearDown(player.dispose);
      await player.playSongs([song]);
      final covers = Covers(database, temp.path);
      final artwork = ArtworkController(covers, player, settings);
      addTearDown(artwork.dispose);
      while (artwork.current?.large == null) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(artwork.colors.seed, kept);
      await until(() => covers.idle);
    });
  });
}
