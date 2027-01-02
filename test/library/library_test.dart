import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/library/scanner.dart';
import 'package:nazuna/model/song.dart';
import 'package:path/path.dart' as p;

import '../support/data.dart';
import '../support/fakes.dart';
import '../support/songs.dart';

void main() {
  late String folder;
  late Database database;

  setUp(() {
    folder = temporaryFolder().path;
    database = memoryDatabase();
    Directory(p.join(folder, 'music')).createSync();
  });

  String at(String path) => p.joinAll([folder, ...path.split('/')]);

  void copy(String fixture, String to) => copyFixture(fixture, at(to));

  /// The library of the folder `music` in the next run of the app.
  Future<Library> open() async {
    await database.settled;
    return scanned(database, at('music'));
  }

  Set<String> names(Library library) => {
    for (final song in library.songs) p.basename(song.path),
  };

  group('a change of the files shows by itself', () {
    late Library library;

    /// A library that only waits for the files to settle as long as a test can.
    Future<void> watch() async {
      library = Library(
        database,
        FolderSource(at('music')),
        quiet: const Duration(milliseconds: 20),
      );
      addTearDown(library.dispose);
      await library.start();
    }

    test('when one is added', () async {
      await watch();
      copy('song.ogg', 'music/new.ogg');
      await until(() => names(library).contains('new.ogg'));
    });

    test('when one is renamed', () async {
      copy('song.ogg', 'music/old.ogg');
      await watch();
      File(at('music/old.ogg')).renameSync(at('music/new.ogg'));
      await until(() => names(library).single == 'new.ogg');
    });

    test('when one is removed', () async {
      copy('song.ogg', 'music/old.ogg');
      await watch();
      File(at('music/old.ogg')).deleteSync();
      await until(() => library.songs.isEmpty);
    });

    test('when a link leads elsewhere, also later on', () async {
      copy('song.flac', 'v1/one.flac');
      copy('song.mp3', 'v2/two.mp3');
      final link = Link(at('music/a'))..createSync(at('v1'));
      await watch();
      expect(names(library), {'one.flac'});
      link
        ..deleteSync()
        ..createSync(at('v2'));
      await until(() => names(library).single == 'two.mp3');
      copy('song.opus', 'v2/later.opus');
      await until(() => names(library).contains('later.opus'));
    });
  });

  group('a folder that is away for now', () {
    test('keeps its songs', () async {
      copy('song.flac', 'music/one.flac');
      final library = await open();
      Directory(at('music')).renameSync(at('away'));
      await library.scanNow();
      expect(names(library), {'one.flac'});
    });

    test('keeps its songs behind a link, until that is removed', () async {
      copy('song.flac', 'disk/deep/one.flac');
      final link = Link(at('music/disk'))..createSync(at('disk'));
      final library = await open();
      Directory(at('disk')).renameSync(at('away'));
      await library.scanNow();
      expect(names(library), {'one.flac'});
      link.deleteSync();
      await library.scanNow();
      expect(library.songs, isEmpty);
    });

    test('keeps its songs over a restart, as they were', () async {
      copy('song.flac', 'music/one.flac');
      final song = (await open()).songs.single;
      Directory(at('music')).renameSync(at('away'));
      final again = (await open()).songs.single;
      expect('${again.toRow()}', '${song.toRow()}');
      expect(again.added, song.added);
    });
  });

  group('without the permission to see files', () {
    late _LockedSource source;
    late Library library;

    setUp(() {
      source = _LockedSource(at('music'));
      library = Library(database, source);
      addTearDown(library.dispose);
    });

    test('there is an error in place of songs', () async {
      await library.start();
      expect(library.error, isA<NoPermission>());
      expect(library.ready, isTrue);
    });

    test('songs show while they are found once it is given', () async {
      const count = 20;
      for (var i = 0; i < count; i++) {
        copy('song.mp3', 'music/$i.mp3');
      }
      await library.start();
      source.locked = false;
      final seen = <(bool ready, int songs)>{};
      library.addListener(() {
        if (library.error == null) {
          seen.add((library.ready, library.songs.length));
        }
      });
      await library.scanNow();
      expect(seen.first, (false, 0));
      expect(seen.any((s) => s.$2 > 0 && s.$2 < count), isTrue);
      expect(seen.last, (true, count));
    });

    test('a file to open is found once it is given', () async {
      copy('song.mp3', 'music/song.mp3');
      await library.start();
      final found = library.find((
        name: 'song.mp3',
        path: null,
        matches: (song) => song.path == at('music/song.mp3'),
      ));
      await pumpEventQueue();
      source.locked = false;
      await library.scanNow();
      expect((await found)?.path, at('music/song.mp3'));
    });
  });

  group('a file to open', () {
    Future<Song?> find(Library library, String path) => library.find((
      name: p.basename(path),
      path: path,
      matches: (song) => song.path == path,
    ));

    test('outside the folders is found without being listed', () async {
      copy('song.ogg', 'elsewhere.ogg');
      final library = await open();
      final song = await find(library, at('elsewhere.ogg'));
      expect(song!.title, '夜明けの歌');
      expect(library.byId(song.id), song);
      expect(library.songs, isEmpty);
    });

    test('outside the folders stays known after a scan', () async {
      copy('song.ogg', 'elsewhere.ogg');
      final library = await open();
      final song = await find(library, at('elsewhere.ogg'));
      await library.scanNow();
      expect(library.latest(song!), song);
    });

    test('with the audio of a listed song is that song', () async {
      copy('song.flac', 'music/one.flac');
      copy('song.flac', 'copy.flac');
      final library = await open();
      final copied = await find(library, at('copy.flac'));
      expect(copied!.path, at('copy.flac'));
      expect(copied.id, library.songs.single.id);
    });

    test('is the same song once it is moved into the folders', () async {
      copy('song.ogg', 'elsewhere.ogg');
      final library = await open();
      final song = (await find(library, at('elsewhere.ogg')))!;
      File(at('elsewhere.ogg')).renameSync(at('music/moved.ogg'));
      await library.scanNow();
      expect(library.latest(song)!.path, at('music/moved.ogg'));
    });

    test('too new for its path to be known is scanned for', () async {
      final library = await open();
      copy('song.ogg', 'music/new.ogg');
      final song = await library.find((
        name: 'new.ogg',
        path: null,
        matches: (song) => p.basename(song.path) == 'new.ogg',
      ));
      expect(song!.path, at('music/new.ogg'));
    });

    test('that holds no audio is not found', () async {
      copy('cover.png', 'cover.png');
      expect(await find(await open(), at('cover.png')), isNull);
    });
  });

  group('songs too short to show', () {
    test('are hidden, but still known', () async {
      copy('song.flac', 'music/one.flac');
      final library = await open();
      final song = library.songs.single;
      library.shortest = const Duration(seconds: 1);
      expect(library.songs, isEmpty);
      expect(library.byId(song.id), song);
    });

    test('come back once they may, also after a restart', () async {
      copy('song.flac', 'music/one.flac');
      await open();
      final library = Library(database, FolderSource(at('music')))
        ..shortest = const Duration(seconds: 1);
      addTearDown(library.dispose);
      await library.start();
      expect(library.songs, isEmpty);
      library.shortest = Duration.zero;
      expect(library.songs, hasLength(1));
    });
  });

  group('a song stays the same', () {
    /// Puts one.flac in the library, and calls [change] on its files.
    Future<(Song, Library)> after(void Function() change) async {
      copy('song.flac', 'music/one.flac');
      final library = await open();
      final before = library.songs.single;
      change();
      await library.scanNow();
      return (before, library);
    }

    test('when its file is renamed', () async {
      final (before, library) = await after(
        () => File(at('music/one.flac')).renameSync(at('music/two.flac')),
      );
      expect(library.songs.single.id, before.id);
    });

    test('when its tags change', () async {
      copy('song.mp3', 'music/one.mp3');
      final library = await open();
      final before = library.songs.single;
      File(at('music/one.mp3')).deleteSync();
      // The same audio with other tags
      copy('song-v23.mp3', 'music/other.mp3');
      await library.scanNow();
      expect(library.songs.single.id, before.id);
    });

    test('when other audio takes the place of its file', () async {
      final (before, library) = await after(
        () => copy('song.mp3', 'music/one.flac'),
      );
      final song = library.songs.single;
      expect(song.audioId, isNot(before.audioId));
      expect((song.id, song.added), (before.id, before.added));
      expect((await open()).songs.single.id, before.id);
    });

    test('when it moves and a new file takes its name', () async {
      final (before, library) = await after(() {
        File(at('music/one.flac')).renameSync(at('music/two.flac'));
        copy('song.mp3', 'music/one.flac');
      });
      expect(library.byPath(at('music/two.flac'))!.id, before.id);
      expect(library.byPath(at('music/one.flac'))!.id, isNot(before.id));
    });

    test('when its file comes back after a while', () async {
      final (before, library) = await after(
        () => File(at('music/one.flac')).renameSync(at('away.flac')),
      );
      expect(library.songs, isEmpty);
      Collections(database).toggleFavorite(before);
      File(at('away.flac')).renameSync(at('music/two.flac'));
      final back = (await open()).songs.single;
      expect((back.id, back.added), (before.id, before.added));
    });
  });

  group('what the analysis found', () {
    const sound = (start: Duration(milliseconds: 10), end: null);

    test('is kept over a restart', () async {
      copy('song.flac', 'music/one.flac');
      final library = await open();
      final song = library.songs.single;
      library.setAnalyzed(song, sound, song.duration);
      expect((await open()).soundOf(song), sound);
    });

    test('is given up once the audio changes', () async {
      copy('song.flac', 'music/one.flac');
      final library = await open();
      final song = library.songs.single;
      library.setAnalyzed(song, sound, song.duration);
      copy('song.mp3', 'music/one.flac');
      await library.scanNow();
      expect(library.soundOf(song), isNull);
      expect((await open()).soundOf(song), isNull);
    });

    test('is not taken for audio that has changed since', () async {
      copy('song.flac', 'music/one.flac');
      final library = await open();
      final old = library.songs.single;
      copy('song.mp3', 'music/one.flac');
      await library.scanNow();
      library.setAnalyzed(old, sound, old.duration);
      expect(library.soundOf(library.songs.single), isNull);
    });

    test('is the length of every file with that audio', () async {
      const length = Duration(seconds: 42);
      copy('song.mp3', 'music/one.mp3');
      copy('song.mp3', 'music/two.mp3');
      final library = await open();
      library.setAnalyzed(library.songs.first, sound, length);
      for (final library in [library, await open()]) {
        expect(library.songs.map((s) => s.duration), [length, length]);
      }
    });
  });

  group('files read again by a version that knows better', () {
    const wrong = Duration(seconds: 9);
    late Song before;

    setUp(() async {
      copy('song.flac', 'music/one.flac');
      before = (await open()).songs.single;
      await database.settled;
      await database
          .update(database.files)
          .write(const FilesCompanion(title: Value('garbled')));
      await database
          .update(database.songs)
          .write(SongsCompanion(durationMs: Value(wrong.inMilliseconds)));
    });

    test('are not read again without need', () async {
      expect((await open()).songs.single.title, 'garbled');
    });

    test('get their tags and length anew, for good', () async {
      await database.forgetTags();
      for (var run = 0; run < 2; run++) {
        final song = (await open()).songs.single;
        expect(song.title, '夜明けの歌');
        expect((song.duration, song.added), (before.duration, before.added));
      }
    });

    test('keep the length that the analysis found', () async {
      const heard = Duration(seconds: 7);
      final library = await open();
      library.setAnalyzed(library.songs.single, (
        start: Duration.zero,
        end: null,
      ), heard);
      await database.settled;
      await database.forgetTags();
      expect((await open()).songs.single.duration, heard);
    });
  });

  group('groups', () {
    /// A library of songs that only their tags tell apart.
    Future<Library> of(List<Song> songs) => libraryOf(database, songs);

    test('of albums tell two of the same name by their artists', () async {
      final library = await of([
        song('a', artist: 'A', album: 'Best'),
        song('b', artist: 'B', album: 'Best'),
      ]);
      expect(library.albums, hasLength(2));
    });

    test('leave out songs without an album or an artist', () async {
      final library = await of([song('a')]);
      expect(library.albums, isEmpty);
      expect(library.artists, isEmpty);
    });

    test('of an album are in the order of its tracks', () async {
      final library = await of([
        song('a', album: 'Best', track: 2),
        song('b', album: 'Best', track: 1),
      ]);
      expect(library.albums.single.songs.map((s) => s.title), ['b', 'a']);
    });

    test('of an artist go from the oldest album to the newest', () async {
      final library = await of([
        song('a', artist: 'A', album: 'Third'),
        song('b', artist: 'A', album: 'Second', date: '2020-05-01'),
        song('c', artist: 'A', album: 'First', date: '1999'),
      ]);
      expect(library.artists.single.songs.map((s) => s.title), ['c', 'b', 'a']);
    });

    test('of genres hold a song under each of its own', () async {
      final library = await of([
        song('a', genres: ['Pop', 'Rock']),
        song('b', genres: ['Rock']),
      ]);
      expect(
        {for (final g in library.genres) g.name: g.songs.length},
        {'Pop': 1, 'Rock': 2},
      );
    });

    test('of folders are named after the last part of their path', () async {
      final library = await of([song('a', path: '/music/Rock/a.flac')]);
      expect(library.folders.single.name, 'Rock');
      expect(library.folder('/music/Rock')!.songs, library.songs);
    });
  });
}

class _LockedSource extends FolderSource {
  _LockedSource(super.folder);

  bool locked = true;

  @override
  Future<ScanRequest> request(Map<String, Song> known) async => locked
      ? throw const NoPermission()
      : ScanRequest(roots: [root], known: known, pause: Duration.zero);
}
