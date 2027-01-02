import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/backup.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/model/song.dart';
import 'package:path/path.dart' as p;

import '../support/data.dart';
import '../support/songs.dart';

/// What one device has.
class _Device {
  _Device._(this.database, this.library)
    : collections = Collections(database),
      stats = PlayStats(database);

  /// A device with the songs called [names], which get their ids from [firstId] on.
  static Future<_Device> having(
    List<String> names, {
    required int firstId,
  }) async {
    final database = memoryDatabase();
    final songs = [
      for (final (i, name) in names.indexed)
        song(name).identified(
          id: firstId + i,
          added: 0,
          duration: const Duration(minutes: 3),
        ),
    ];
    return _Device._(database, await libraryOf(database, songs));
  }

  final Database database;
  final Library library;
  final settings = Settings();
  Collections collections;
  PlayStats stats;

  Backup get backup => Backup(
    database: database,
    settings: settings,
    library: library,
    collections: collections,
    stats: stats,
  );

  Song operator [](String title) =>
      library.songs.singleWhere((song) => song.title == title);

  List<String?> titles(List<int> ids) => [
    for (final id in ids) library.byId(id)?.title,
  ];

  List<String?> get favorites => titles(collections.favorites);

  Map<String, List<String?>> get playlists => {
    for (final playlist in collections.playlists)
      playlist.name: titles([for (final s in playlist.songs) s.songId]),
  };

  (int, int) counts(String title) {
    final SongStats(:plays, :skips) = stats.of(this[title]);
    return (plays, skips);
  }

  /// Starts the app again on what is saved.
  Future<void> restart() async {
    await database.settled;
    collections = Collections(database);
    stats = PlayStats(database);
    await collections.load();
    await stats.load();
  }
}

/// Puts two songs of a playlist in the same place, which the database refuses only once it writes them.
String _broken(String backup) =>
    backup.replaceFirst('"position":1', '"position":0');

void main() {
  late _Device old;
  late _Device other;

  setUp(() async {
    old = await _Device.having(['a', 'b'], firstId: 1);
    other = await _Device.having(['b', 'a'], firstId: 1);
  });

  group('a backup takes to a device where the songs have other ids', () {
    test('the favorites in their order', () async {
      old.collections.addFavorites([old['a'], old['b']]);
      await other.backup.restore(await old.backup.write());
      expect(other.favorites, old.favorites);
      await other.restart();
      expect(other.favorites, old.favorites);
    });

    test('the playlists in their order, also empty ones', () async {
      old.collections
        ..createPlaylist('Both', [old['a'], old['b'], old['a']])
        ..createPlaylist('Empty');
      await other.backup.restore(await old.backup.write());
      for (var run = 0; run < 2; run++) {
        expect(other.playlists, {
          'Both': ['a', 'b', 'a'],
          'Empty': <String>[],
        });
        await other.restart();
      }
    });

    test('the plays and skips', () async {
      old.stats
        ..save(listen(old['a']))
        ..save(listen(old['a']))
        ..save(listen(old['b'], seconds: 0, ending: PlayEnding.skipped));
      await other.backup.restore(await old.backup.write());
      for (var run = 0; run < 2; run++) {
        expect(other.counts('a'), (2, 0));
        expect(other.counts('b'), (0, 1));
        await other.restart();
      }
    });

    test('the settings, except for those of the old device', () async {
      old.settings
        ..setFolders(['/only/here'])
        ..theme = ThemeChoice.dark;
      await other.backup.restore(await old.backup.write());
      expect(other.settings.theme, ThemeChoice.dark);
      expect(other.settings.folders, isNull);
    });
  });

  test('a backup takes the place of what was there', () async {
    other.collections
      ..addFavorites([other['a']])
      ..createPlaylist('Gone', [other['b']]);
    other.stats.save(listen(other['a']));
    await other.backup.restore(await old.backup.write());
    expect(other.favorites, isEmpty);
    expect(other.playlists, isEmpty);
    expect(other.counts('a'), (0, 0));
  });

  group('a song not on the device', () {
    late String folder;
    late _Device old;
    late _Device fresh;

    /// A device with the music in the folder [name].
    Future<_Device> over(String name) async {
      final database = memoryDatabase();
      return _Device._(database, await scanned(database, p.join(folder, name)));
    }

    setUp(() async {
      folder = temporaryFolder().path;
      copyFixture('song.flac', p.join(folder, 'old/song.flac'));
      old = await over('old');
      fresh = await over('new');
    });

    Future<void> arrive() async {
      copyFixture('song.flac', p.join(folder, 'new/song.flac'));
      await fresh.library.scanNow();
    }

    test('stays a favorite until it is there', () async {
      old.collections.addFavorites(old.library.songs);
      await fresh.backup.restore(await old.backup.write());
      expect(fresh.favorites, [null]);
      await arrive();
      expect(fresh.favorites, ['夜明けの歌']);
    });

    test('can still be added after a restore that failed', () async {
      final [song] = old.library.songs;
      old.collections.createPlaylist('Twice', [song, song]);
      final broken = _broken(await old.backup.write());
      await expectLater(fresh.backup.restore(broken), throwsException);
      await arrive();
      await fresh.database.settled;
      final rows = await fresh.database.select(fresh.database.songs).get();
      expect(rows.map((row) => row.audioId), [song.audioId]);
    });
  });

  group('a song that plays during a restore', () {
    test('is not counted twice', () async {
      final playing = listen(old['a']);
      old.stats.save(playing);
      await old.backup.restore(await old.backup.write());
      old.stats.save(playing..time *= 2);
      expect(old.counts('a'), (1, 0));
      await old.restart();
      expect(old.counts('a'), (1, 0));
    });

    test('counts once it was heard for long enough', () async {
      final playing = listen(old['a'], seconds: 0);
      old.stats.save(playing);
      final early = await old.backup.write();
      old.stats.save(playing..time = old['a'].duration);
      await old.backup.restore(early);
      expect(old.counts('a'), (0, 0));
      old.stats.save(playing);
      expect(old.counts('a'), (1, 0));
      await old.restart();
      expect(old.counts('a'), (1, 0));
    });
  });

  test('a restore that fails halfway changes nothing', () async {
    old.collections.createPlaylist('Both', [old['a'], old['b']]);
    old.settings.theme = ThemeChoice.dark;
    final broken = _broken(await old.backup.write());
    other.collections
      ..addFavorites([other['a']])
      ..createPlaylist('Mine', [other['a']]);
    other.stats.save(listen(other['a']));
    final before = await other.backup.write();

    await expectLater(other.backup.restore(broken), throwsException);
    expect(await other.backup.write(), before);
    expect(other.playlists, {
      'Mine': ['a'],
    });
    expect(other.counts('a'), (1, 0));
  });

  group('is no backup, and changes nothing:', () {
    late String whole;

    setUp(() async {
      old.stats.save(listen(old['a']));
      old.settings.theme = ThemeChoice.dark;
      whole = await old.backup.write();
      other.collections.addFavorites([other['a']]);
    });

    for (final (what, text) in <(String, String Function(String whole))>[
      ('other text', (_) => 'not json'),
      ('a list', (_) => '[]'),
      ('another JSON file', (_) => '{}'),
      (
        'one with an empty song',
        (whole) => whole.replaceFirst('"songs":[', '"songs":[{},'),
      ),
      (
        'one with a setting of another type',
        (whole) => whole.replaceFirst('"language":null', '"language":1'),
      ),
      (
        'one with an ending that there is not',
        (whole) => whole.replaceFirst('"ending":"', '"ending":"un'),
      ),
      (
        'one without a list of plays',
        (whole) => whole.replaceFirst('"plays":[', '"plays":7,"was":['),
      ),
    ]) {
      test(what, () async {
        final damaged = text(whole);
        expect(damaged, isNot(whole));
        await expectLater(other.backup.restore(damaged), throwsFormatException);
        expect(other.favorites, ['a']);
        expect(other.settings.theme, ThemeChoice.system);
      });
    }
  });
}
