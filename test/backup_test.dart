import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/backup.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/library/song.dart';
import 'package:nazuna/playback/equalizer.dart';
import 'package:path/path.dart' as p;

import 'support.dart';

/// The data of one device, with the music in a folder of its own.
class _Device {
  _Device(this.database, String music)
    : library = Library(database, FolderSource(music)),
      collections = Collections(database),
      stats = PlayStats(database);

  final Database database;
  final Library library;
  final Collections collections;
  final PlayStats stats;
  final settings = Settings();
  late final backup = Backup(
    database: database,
    settings: settings,
    library: library,
    collections: collections,
    stats: stats,
  );

  Song song(String name) =>
      library.songs.firstWhere((s) => s.path.endsWith(name));

  List<String> titles(List<int> ids) => [
    for (final id in ids)
      switch (library.byId(id)) {
        final song? => p.basename(song.path),
        null => 'missing',
      },
  ];
}

void main() {
  late Directory temp;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  setUp(() => temp = Directory.systemTemp.createTempSync('nazuna'));
  tearDown(() => delete(temp));

  Future<_Device> device(String name, List<String> files) async {
    final music = Directory('${temp.path}/$name')..createSync();
    for (final file in files) {
      File('test/fixtures/$file').copySync('${music.path}/$file');
    }
    final device = _Device(memoryDatabase(), music.path);
    addTearDown(device.library.dispose);
    await device.library.start();
    return device;
  }

  test('takes everything to a device with other ids, and back', () async {
    final old = await device('old', ['song.flac', 'song.mp3']);
    final flac = old.song('flac');
    final mp3 = old.song('mp3');
    old.collections
      ..addFavorites([mp3, flac])
      ..createPlaylist('Both', [flac, mp3, flac])
      ..createPlaylist('Empty');
    old.stats
      ..save(listen(flac))
      ..save(listen(flac))
      ..save(listen(mp3, seconds: 0, ending: PlayEnding.skipped));
    old.settings
      ..setFolders(['/only/here'])
      ..theme = ThemeChoice.dark
      ..setGrid(Section.albums, true)
      ..equalizer = Equalizer(
        on: true,
        gains: [for (final _ in equalizerBands) 1.5],
      );
    final text = await old.backup.write();

    // Found first, so it has the id the other song has there
    final fresh = await device('new', ['song.mp3']);
    File('test/fixtures/song.flac').copySync('${temp.path}/new/song.flac');
    await fresh.library.scanNow();
    fresh.collections
      ..addFavorites([fresh.song('mp3')])
      ..createPlaylist('Gone', [fresh.song('mp3')]);
    fresh.stats.save(listen(fresh.song('mp3')));
    final before = await fresh.backup.write();
    await fresh.backup.restore(text);

    void check(Collections collections, PlayStats stats) {
      expect(fresh.titles(collections.favorites), ['song.flac', 'song.mp3']);
      expect(
        [for (final p in collections.playlists) p.name],
        ['Both', 'Empty'],
      );
      expect(
        fresh.titles([
          for (final s in collections.playlists.first.songs) s.songId,
        ]),
        ['song.flac', 'song.mp3', 'song.flac'],
      );
      expect(stats.of(fresh.song('flac')).plays, 2);
      expect(stats.of(fresh.song('mp3')).plays, 0);
      expect(stats.of(fresh.song('mp3')).skips, 1);
    }

    check(fresh.collections, fresh.stats);
    expect(fresh.settings.theme, ThemeChoice.dark);
    expect(fresh.settings.isGrid(Section.albums), isTrue);
    expect(fresh.settings.equalizer, old.settings.equalizer);
    expect(fresh.settings.folders, isNull);
    expect(fresh.song('flac').added, flac.added);

    await fresh.database.settled;
    final collections = Collections(fresh.database);
    final stats = PlayStats(fresh.database);
    await collections.load();
    await stats.load();
    check(collections, stats);

    await fresh.backup.restore(before);
    expect(fresh.titles(fresh.collections.favorites), ['song.mp3']);
    expect(fresh.collections.playlists.single.name, 'Gone');
    expect(fresh.stats.of(fresh.song('mp3')).plays, 1);
    expect(fresh.stats.of(fresh.song('flac')).plays, 0);
    expect(fresh.settings.theme, ThemeChoice.system);
  });

  test('keeps songs that are not on the device until they are', () async {
    final old = await device('old', ['song.flac']);
    old.collections.addFavorites([old.song('flac')]);
    final fresh = await device('new', []);
    await fresh.backup.restore(await old.backup.write());
    expect(fresh.titles(fresh.collections.favorites), ['missing']);
    File('test/fixtures/song.flac').copySync('${temp.path}/new/song.flac');
    await fresh.library.scanNow();
    expect(fresh.titles(fresh.collections.favorites), ['song.flac']);
    await fresh.database.settled;
  });

  test('a song that plays on is not counted twice', () async {
    final one = await device('music', ['song.flac']);
    final playing = listen(one.song('flac'));
    one.stats.save(playing);
    await one.backup.restore(await one.backup.write());
    playing.time *= 2;
    one.stats.save(playing);
    await one.database.settled;
    expect(one.stats.of(one.song('flac')).plays, 1);
    final plays = await one.database.select(one.database.plays).get();
    expect(plays.single.listenedMs, playing.time.inMilliseconds);
  });

  test('a restore that fails halfway changes nothing', () async {
    final old = await device('old', ['song.flac', 'song.mp3']);
    old.collections.createPlaylist('Both', [old.song('flac'), old.song('mp3')]);
    old.settings.theme = ThemeChoice.dark;
    final broken = (await old.backup.write()).replaceFirst(
      '"position":1',
      '"position":0',
    );
    final fresh = await device('new', ['song.flac']);
    fresh.collections
      ..addFavorites([fresh.song('flac')])
      ..createPlaylist('Mine', [fresh.song('flac')]);
    fresh.stats.save(listen(fresh.song('flac')));
    final before = await fresh.backup.write();
    await expectLater(fresh.backup.restore(broken), throwsException);
    expect(await fresh.backup.write(), before);
    expect(fresh.collections.playlists.single.name, 'Mine');
    expect(fresh.stats.of(fresh.song('flac')).plays, 1);
    // The song only the backup had can still be found
    File('test/fixtures/song.mp3').copySync('${temp.path}/new/song.mp3');
    await fresh.library.scanNow();
    await fresh.database.settled;
    expect(
      await fresh.database.select(fresh.database.songs).get(),
      hasLength(2),
    );
  });

  test(
    'a play begun before the backup counts once it is long enough',
    () async {
      final one = await device('music', ['song.flac']);
      final song = one.song('flac');
      final playing = listen(song, seconds: 0);
      one.stats.save(playing);
      final early = await one.backup.write();
      playing.time = song.duration;
      one.stats.save(playing);
      expect(one.stats.of(song).plays, 1);
      await one.backup.restore(early);
      expect(one.stats.of(song).plays, 0);
      one.stats.save(playing);
      expect(one.stats.of(song).plays, 1);
      await one.database.settled;
      expect(await one.database.select(one.database.plays).get(), hasLength(1));
    },
  );

  test('another file changes nothing', () async {
    final one = await device('music', ['song.flac']);
    one.stats.save(listen(one.song('flac')));
    one.collections.addFavorites([one.song('flac')]);
    one.settings.theme = ThemeChoice.dark;
    final whole = await one.backup.write();
    one.settings.theme = ThemeChoice.light;
    for (final text in [
      'not json',
      '[]',
      '{}',
      whole.replaceFirst('"songs":[', '"songs":[{},'),
      whole.replaceFirst('"language":null', '"language":1'),
      whole.replaceFirst('"ending":"', '"ending":"un'),
      whole.replaceFirst('"plays":[', '"plays":7,"was":['),
    ]) {
      await expectLater(
        one.backup.restore(text),
        throwsFormatException,
        reason: text,
      );
    }
    expect(one.collections.favorites, hasLength(1));
    expect(one.settings.theme, ThemeChoice.light);
  });
}
