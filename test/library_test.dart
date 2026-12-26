import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/library/loudness.dart';
import 'package:nazuna/library/scanner.dart';
import 'package:nazuna/library/search.dart';
import 'package:nazuna/library/song.dart';
import 'package:nazuna/library/sort.dart';
import 'package:nazuna/ui/sections.dart';
import 'package:path/path.dart' as p;

import 'support.dart';

void main() {
  late Directory temp;
  late Database database;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('nazuna');
    database = memoryDatabase();
  });
  tearDown(() => delete(temp));

  String at(String path) => p.joinAll([temp.path, ...path.split('/')]);

  void copy(String fixture, String to) {
    final target = File('${temp.path}/$to')..parent.createSync(recursive: true);
    File('test/fixtures/$fixture').copySync(target.path);
  }

  Library library() => Library(database, FolderSource(at('music')));

  test('follows symlinks without looping or listing a file twice', () {
    copy('song.flac', 'store/library/one.flac');
    copy('song.mp3', 'store/library/deep/two.mp3');
    copy('cover.png', 'store/library/cover.png');
    Directory(at('music')).createSync();
    Link(at('music/a')).createSync(at('store/library'));
    Link(at('music/b')).createSync(at('store/library/deep'));
    Link(at('store/library/loop')).createSync(at('music'));
    Link(at('music/broken')).createSync('/nowhere');
    final result = scanSync(ScanRequest(roots: [at('music')]));
    expect(result.songs.map((s) => s.path), [
      at('music/a/deep/two.mp3'),
      at('music/a/one.flac'),
    ]);
  });

  test('a song that comes back keeps the time it was added', () async {
    copy('song.flac', 'music/one.flac');
    final first = library();
    await first.start();
    final added = first.songs.single.added;
    File(at('music/one.flac')).renameSync(at('away.flac'));
    await first.scanNow();
    expect(first.songs, isEmpty);
    first.dispose();
    File(at('away.flac')).renameSync(at('music/two.flac'));
    final second = library();
    addTearDown(second.dispose);
    await second.start();
    expect(second.songs.single.added, added);
  });

  test('leaves files unchanged', () {
    copy('song.flac', 'music/one.flac');
    final file = File(at('music/one.flac'));
    final before = (file.readAsBytesSync(), file.lastModifiedSync());
    scanSync(ScanRequest(roots: [at('music')]));
    expect(file.readAsBytesSync(), before.$1);
    expect(file.lastModifiedSync(), before.$2);
  });

  test('notices added, renamed, relinked, and removed files', () async {
    copy('song.flac', 'v1/one.flac');
    copy('song.mp3', 'v2/one.flac');
    Directory(at('music')).createSync();
    final link = Link(at('music/a'))..createSync(at('v1'));
    final lib = Library(
      database,
      FolderSource(at('music')),
      quiet: const Duration(milliseconds: 20),
    );
    addTearDown(lib.dispose);
    await lib.start();
    expect(lib.songs, hasLength(1));
    final audio = lib.songs.single.audioId;

    copy('song.ogg', 'music/new.ogg');
    await until(() => lib.songs.length == 2);

    File(at('music/new.ogg')).renameSync(at('music/x.ogg'));
    await until(() => lib.byPath(at('music/x.ogg')) != null);

    link
      ..deleteSync()
      ..createSync(at('v2'));
    await until(() => lib.byPath(at('music/a/one.flac'))?.audioId != audio);

    copy('song.opus', 'v2/later.opus');
    await until(() => lib.songs.length == 3);

    File(at('music/x.ogg')).deleteSync();
    await until(() => lib.songs.length == 2);
  });

  test('shows songs while they are found once access is given', () async {
    const count = 20;
    for (var i = 0; i < count; i++) {
      copy('song.mp3', 'music/$i.mp3');
    }
    final source = _LockedSource(at('music'));
    final lib = Library(database, source);
    addTearDown(lib.dispose);
    await lib.start();
    expect(lib.error, isA<NoPermission>());
    expect(lib.ready, isTrue);
    source.locked = false;
    final seen = <(bool ready, int songs)>{};
    lib.addListener(() {
      if (lib.error == null) seen.add((lib.ready, lib.songs.length));
    });
    await lib.scanNow();
    expect(seen.first, (false, 0));
    expect(seen.any((s) => s.$2 > 0 && s.$2 < count), isTrue);
    expect(seen.last, (true, count));
    await database.settled;
    expect(await database.select(database.files).get(), hasLength(count));
  });

  test('finds a file once access is given', () async {
    copy('song.mp3', 'music/song.mp3');
    final source = _LockedSource(at('music'));
    final lib = Library(database, source);
    addTearDown(lib.dispose);
    await lib.start();
    final found = lib.find((song) => song.path == at('music/song.mp3'));
    await pumpEventQueue();
    source.locked = false;
    await lib.scanNow();
    expect((await found)?.path, at('music/song.mp3'));
  });

  test('keeps the songs of a folder that is away for now', () async {
    copy('song.flac', 'disk/one.flac');
    copy('song.mp3', 'disk/deep/two.mp3');
    copy('song.ogg', 'music/here.ogg');
    Link(at('music/disk')).createSync(at('disk'));
    final lib = library();
    addTearDown(lib.dispose);
    await lib.start();
    expect(lib.songs, hasLength(3));

    Directory(at('disk')).renameSync(at('away'));
    await lib.scanNow();
    expect(lib.songs, hasLength(3));
    Directory(at('music')).renameSync(at('gone'));
    await lib.scanNow();
    expect(lib.songs, hasLength(3));

    Directory(at('gone')).renameSync(at('music'));
    Link(at('music/disk')).deleteSync();
    await lib.scanNow();
    expect(lib.songs, hasLength(1));
  });

  test('hides short songs without forgetting them', () async {
    copy('song.flac', 'music/one.flac');
    copy('song.mp3', 'music/two.mp3');
    final first = library();
    addTearDown(first.dispose);
    await first.start();
    expect(first.songs, hasLength(2));
    final song = first.songs.first;
    first.shortest = const Duration(seconds: 1);
    expect(first.songs, isEmpty);
    expect(first.byPath(song.path), isNull);
    expect(first.byId(song.id)?.path, song.path);
    await first.scanNow();
    first.shortest = Duration.zero;
    expect(first.songs, hasLength(2));

    final again = library()..shortest = const Duration(seconds: 1);
    addTearDown(again.dispose);
    await again.start();
    again.shortest = Duration.zero;
    expect(again.songs, hasLength(2));
  });

  test('starts from the cache', () async {
    copy('song.flac', 'music/one.flac');
    final first = library();
    await first.start();
    first.dispose();
    Directory(at('music')).renameSync(at('away'));
    final again = library();
    addTearDown(again.dispose);
    await again.start();
    expect('${again.songs.single.toRow()}', '${first.songs.single.toRow()}');
    expect(again.songs.single.added, first.songs.single.added);
  });

  test('favorites and playlists survive a rename and a retag', () async {
    copy('song.flac', 'music/one.flac');
    copy('song.mp3', 'music/two.mp3');
    final lib = library();
    addTearDown(lib.dispose);
    await lib.start();
    final collections = Collections(database);
    for (final song in lib.songs) {
      collections.toggleFavorite(song);
    }
    collections.createPlaylist('Mix', lib.songs);

    Directory(at('music/moved')).createSync();
    File(at('music/one.flac')).renameSync(at('music/moved/renamed.flac'));
    // The same audio with other tags
    File(at('music/two.mp3')).deleteSync();
    copy('song-v23.mp3', 'music/three.mp3');
    await lib.scanNow();

    final loaded = Collections(database);
    await loaded.load();
    expect(lib.songs, hasLength(2));
    expect(lib.songs.every(loaded.isFavorite), isTrue);
    expect(
      loaded.playlists.single.songs.map((e) => lib.byId(e.songId)).toSet(),
      lib.songs.toSet(),
    );
  });

  test('new audio under the same name is still the same song', () async {
    copy('song.flac', 'music/one.flac');
    final lib = library();
    addTearDown(lib.dispose);
    await lib.start();
    final before = lib.songs.single;
    final collections = Collections(database)..toggleFavorite(before);
    File(at('music/one.flac')).renameSync(at('music/two.flac'));
    await lib.scanNow();
    copy('song.mp3', 'music/two.flac');
    await lib.scanNow();
    final after = lib.songs.single;
    expect(after.audioId, isNot(before.audioId));
    expect((after.id, after.added), (before.id, before.added));
    expect(collections.isFavorite(after), isTrue);
    await database.settled;
    final row = await database.select(database.songs).getSingle();
    expect((row.id, row.audioId), (after.id, after.audioId));
  });

  test('keeps where the sound is until the audio changes', () async {
    copy('song.flac', 'music/one.flac');
    final first = library();
    await first.start();
    const sound = (start: Duration(milliseconds: 10), end: null);
    first.setAnalyzed(first.songs.single, sound, first.songs.single.duration);
    await database.settled;
    first.dispose();
    final second = library();
    addTearDown(second.dispose);
    await second.start();
    final song = second.songs.single;
    expect(second.soundOf(song), sound);

    copy('song.mp3', 'music/one.flac');
    await second.scanNow();
    second.setAnalyzed(song, sound, song.duration);
    expect(second.soundOf(second.songs.single), isNull);
    await database.settled;
    final row = await database.select(database.songs).getSingle();
    expect(row.soundStartMs, isNull);
  });

  test('takes the true length from the analysis, for every file', () async {
    copy('song.mp3', 'music/one.mp3');
    copy('song.mp3', 'music/two.mp3');
    final first = library();
    await first.start();
    final song = first.songs.first;
    const length = Duration(seconds: 42);
    first.setAnalyzed(song, (start: Duration.zero, end: null), length);
    expect(first.songs.map((s) => s.duration), [length, length]);
    await database.settled;
    first.dispose();
    final second = library();
    addTearDown(second.dispose);
    await second.start();
    expect(second.songs.map((s) => s.duration), [length, length]);
  });

  test('a new file does not take over a song that only moved', () async {
    copy('song.flac', 'music/one.flac');
    final lib = library();
    addTearDown(lib.dispose);
    await lib.start();
    final id = lib.songs.single.id;
    File(at('music/one.flac')).renameSync(at('music/two.flac'));
    copy('song.mp3', 'music/one.flac');
    await lib.scanNow();
    expect(lib.byPath(at('music/two.flac'))!.id, id);
    expect(lib.byPath(at('music/one.flac'))!.id, isNot(id));
  });

  test(
    'forgets gone songs that nothing points at, at the next start',
    () async {
      final file = File(at('nazuna.sqlite'));
      final first = Database(NativeDatabase(file));
      final [plain, favorite, listed, played, queued, filed] = [
        for (final name in [
          'plain',
          'favorite',
          'listed',
          'played',
          'queued',
          'filed',
        ])
          song(name),
      ];
      await first.addSongs([plain, favorite, listed, played, queued, filed]);
      final collections = Collections(first)
        ..toggleFavorite(favorite)
        ..createPlaylist('Mix', [listed]);
      PlayStats(first).save(listen(played));
      await first.settled;
      await first.into(first.files).insert(filed.toRow());
      await first
          .into(first.queueSongs)
          .insert(
            QueueSongRow(
              playPosition: 0,
              originalPosition: 0,
              songId: queued.id,
            ),
          );
      expect(await first.select(first.songs).get(), hasLength(6));
      await first.close();

      final second = Database(NativeDatabase(file));
      final left = await second.select(second.songs).get();
      expect(left.map((s) => s.audioId).toSet(), {
        'favorite',
        'listed',
        'played',
        'queued',
        'filed',
      });
      await second.close();
      collections.dispose();
    },
  );

  test('deleting a playlist deletes its songs, and undo saves them', () async {
    final a = song('a');
    final b = song('b');
    await database.addSongs([a, b]);
    final collections = Collections(database);
    final id = collections.createPlaylist('Mix', [a, b, a]).id;
    collections.createPlaylist('Other', [b]);
    final undo = collections.deletePlaylist(id);
    await database.settled;
    expect(await database.select(database.playlistSongs).get(), hasLength(1));
    undo();
    collections.movePlaylist(0, 1);
    await database.settled;
    final loaded = Collections(database);
    await loaded.load();
    expect(loaded.playlists.map((p) => p.name), ['Other', 'Mix']);
    expect(loaded.playlist(id)!.songs.map((e) => e.songId), [a.id, b.id, a.id]);
  });

  test('favorites keep their order', () async {
    final songs = [
      for (final name in ['a', 'b', 'c']) song(name),
    ];
    await database.addSongs(songs);
    final collections = Collections(database)..addFavorites(songs);
    final undo = collections.toggleFavorite(songs[1]);
    expect(collections.favorites, [songs[2].id, songs[0].id]);
    undo();
    await database.settled;
    final loaded = Collections(database);
    await loaded.load();
    expect(loaded.favorites, [for (final s in songs.reversed) s.id]);
    expect(collections.favorites, loaded.favorites);
  });

  test('undo brings the history back beside plays since', () async {
    final a = song('a');
    final b = song('b');
    await database.addSongs([a, b]);
    final stats = PlayStats(database)
      ..save(listen(a))
      ..save(listen(a, seconds: 5, ending: PlayEnding.skipped))
      ..save(listen(a, seconds: 5));
    final playing = listen(b, seconds: 5);
    stats.save(playing);
    final undo = await stats.forget();
    expect(stats.of(a).plays, 0);
    stats.save(playing..time = const Duration(minutes: 2));
    expect(stats.of(b).plays, 1);
    await undo();
    stats.save(playing..time = const Duration(minutes: 3));
    expect(stats.of(b).plays, 1);
    final loaded = PlayStats(database);
    await loaded.load();
    for (final s in [stats, loaded]) {
      expect((s.of(a).plays, s.of(a).skips, s.of(b).plays), (1, 1, 1));
      expect(s.recent([a, b]), unorderedEquals([a, b]));
    }
  });

  test('undo brings playlists back', () {
    final collections = Collections(database);
    final a = collections.createPlaylist('A');
    collections.createPlaylist('B');
    final undoMove = collections.movePlaylist(0, 1);
    expect(collections.playlists.map((p) => p.name), ['B', 'A']);
    undoMove();
    expect(collections.playlists.map((p) => p.name), ['A', 'B']);
    final undo = collections.deletePlaylist(a.id);
    expect(collections.playlists, hasLength(1));
    undo();
    expect(collections.playlists.first.name, 'A');
  });

  test('undo leaves later edits alone', () async {
    final collections = Collections(database);
    final a = song('a');
    final b = song('b');
    await database.addSongs([a, b]);
    final mix = collections.createPlaylist('Mix', [a, b, a]).id;
    List<int> songs() => [
      for (final e in collections.playlist(mix)!.songs) e.songId,
    ];

    final unlike = collections.toggleFavorite(a);
    final restore = collections.removeFromPlaylist(mix, {
      collections.playlist(mix)!.songs[2],
    });
    expect(songs(), [a.id, b.id]);
    collections.toggleFavorite(b);
    final takeBack = collections.addToPlaylist(mix, [b]);
    final rename = collections.renamePlaylist(mix, 'New');
    unlike();
    expect(collections.favorites, [b.id]);
    restore();
    expect(songs(), [a.id, b.id, a.id, b.id]);
    takeBack();
    expect(songs(), [a.id, b.id, a.id]);
    rename();
    expect(collections.playlist(mix)!.name, 'Mix');

    final undelete = collections.deletePlaylist(mix);
    final other = collections.createPlaylist('Other');
    undelete();
    expect(collections.playlists.map((p) => p.name), ['Mix', 'Other']);
    expect(collections.playlist(other.id)!.name, 'Other');
  });

  group('search', () {
    Song tagged(String title, {String artist = ''}) => Song(
      id: 1,
      audioId: title,
      path: '/$title',
      size: 0,
      modified: DateTime.utc(2026),
      title: title,
      artist: artist,
      artists: [artist],
      album: '',
      albumArtist: '',
      genres: const [],
      languages: const [],
      track: 0,
      disc: 0,
      date: '',
      duration: Duration.zero,
      loudness: const Loudness(),
      cover: null,
      search: searchKey([title, artist]),
      sortKey: sortKeyOf(title),
      added: 0,
    );

    final songs = [
      tagged('夜、萤火虫和你', artist: 'AniFace'),
      tagged('Café Del Mar'),
      tagged('ＬＩＦＥ'),
      tagged('ﾀﾞｰｸ'),
      tagged('所念皆星河', artist: 'CMJ'),
      tagged('夜に駆ける'),
    ];
    List<String> find(String q) =>
        searchSongs(songs, q).map((s) => s.title).toList();

    test('ignores case, width, and accents', () {
      expect(find('cafe del'), ['Café Del Mar']);
      expect(find('CAFÉ'), ['Café Del Mar']);
      expect(find('life'), ['ＬＩＦＥ']);
      expect(find('ｌｉｆｅ'), ['ＬＩＦＥ']);
      expect(find('ダーク'), ['ﾀﾞｰｸ']);
      expect(find('ターク'), isEmpty);
    });

    test('sorts groups by their number of songs, and equal ones by name', () {
      final groups = [
        SongGroup('A', [songs[0]]),
        SongGroup('B', [songs[1], songs[2]]),
        SongGroup('C', [songs[3]]),
      ];
      expect(sortGroups(groups, GroupSort.name), groups);
      expect(
        [for (final g in sortGroups(groups, GroupSort.songs)) g.name],
        ['B', 'A', 'C'],
      );
    });

    test('finds groups by their name or what else they are known by', () {
      final albums = [
        SongGroup('所念皆星河', [songs[4]]),
        SongGroup('Night', [songs[5]]),
      ];
      List<String> found(String q) => [
        for (final g in searchGroups(
          albums,
          q,
          also: (g) => g.songs.first.artist,
        ))
          g.name,
      ];
      expect(found('snjxh'), ['所念皆星河']);
      expect(found('cmj'), ['所念皆星河']);
      expect(found('nigh'), ['Night']);
      expect(found('none'), isEmpty);
    });

    test('finds letters typed in order with some left out, after the rest', () {
      final more = [
        ...songs,
        tagged('Alone', artist: 'Alan Walker'),
        tagged('Walking'),
      ];
      List<String> loose(String q) =>
          searchSongs(more, q).map((s) => s.title).toList();
      expect(loose('alwk'), ['Alone']);
      expect(loose('walk'), ['Walking', 'Alone']);
      expect(loose('cafdm'), ['Café Del Mar']);
      expect(loose('yeni'), ['夜に駆ける']);
      expect(filter(more, 'alwk', (s) => s.search), [6]);
    });

    test('finds Chinese by pinyin and by initials', () {
      expect(find('yinghuochong'), ['夜、萤火虫和你']);
      expect(find('snjxh'), ['所念皆星河']);
      expect(find('xinghe cmj'), ['所念皆星河']);
      expect(find('夜'), hasLength(2));
      expect(find('yeni'), ['夜に駆ける']);
    });

    test('spells other scripts with plain letters', () {
      for (final (text, latin) in const [
        ('ツギハギスタッカート', 'tsugihagisutakkato'),
        ('ティアドロップス', 'tiadoroppusu'),
        ('しゃちょう', 'shachou'),
        ('マッチ', 'matchi'),
        ('きょう', 'kyou'),
        ('フェ', 'fe'),
        ('ウィンク', 'winku'),
        ('イェーイ', 'yei'),
        ('クァ', 'kwa'),
        ('だぃすき', 'daisuki'),
        ('もぅ', 'mou'),
        ('ヴァイオリン', 'vaiorin'),
        ('さよなら', 'sayonara'),
        ('人々', 'renren'),
        ('한국', 'hanguk'),
        ('Straße', 'strasse'),
        ('βios', 'bios'),
      ]) {
        expect(searchKey([text]).split('\n'), contains(latin));
      }
    });
  });

  group('sorting', () {
    test('files every script under the letters that spell it', () {
      final names = [
        'さよなら', '夢笑顔', '海棠仙', 'Hello', 'Éclair', 'βios', '한국', //
        'Track 10', 'Track 2', '10', '9', 'Øre', 'Борис',
      ]..sort((a, b) => sortKeyOf(a).compareTo(sortKeyOf(b)));
      expect(
        [for (final n in names) '${letterOf(sortKeyOf(n))} $n'],
        [
          '# 9', '# 10', 'B βios', 'B Борис', 'E Éclair', 'H 海棠仙', //
          'H 한국', 'H Hello', 'M 夢笑顔', 'O Øre', 'S さよなら',
          'T Track 2', 'T Track 10',
        ],
      );
    });

    test('follows the sort tags of titles, artists, and albums', () async {
      List<int> frame(String id, String text) {
        final data = utf8.encode(text);
        return [...id.codeUnits, 0, 0, 0, data.length + 1, 0, 0, 3, ...data];
      }

      final frames = [
        ...frame('TIT2', '夢笑顔'), ...frame('TSOT', 'ゆめえがお'), //
        ...frame('TPE1', 'The Beatles'), ...frame('TSOP', 'Beatles, The'),
        ...frame('TALB', '青'), ...frame('TSOA', 'あお'),
      ];
      copy('song.mp3', 'music/tagged.mp3');
      final file = File(at('music/tagged.mp3'));
      final bytes = file.readAsBytesSync();
      final old = bytes[6] << 21 | bytes[7] << 14 | bytes[8] << 7 | bytes[9];
      file.writeAsBytesSync([
        ...'ID3'.codeUnits, 4, 0, 0, 0, 0, //
        frames.length >> 7, frames.length & 0x7F, ...frames,
        ...bytes.skip(old + 10),
      ]);
      final lib = library();
      addTearDown(lib.dispose);
      await lib.start();
      final song = lib.songs.single;
      expect(
        (song.title, song.artist, song.album),
        ('夢笑顔', 'The Beatles', '青'),
      );
      expect(letterOf(song.sortKey), 'Y');
      expect(letterOf(lib.artists.single.sortKey), 'B');
      expect(letterOf(lib.albums.single.sortKey), 'A');
      expect(letterOf(sortSongs(lib.songs, SongSort.artist).keys!.single), 'B');
      expect(song.artistSort, 'Beatles, The');
    });

    test('copes with empty, symbol, and multi-line names', () {
      expect(letterOf(sortKeyOf('')), '#');
      expect(letterOf(sortKeyOf('「打上花火」')), '#');
      expect(letterOf(sortKeyOf('A\nB')), 'A');
      expect(letterOf(sortKeyOf('っ')), '#');
    });
  });

  test('a folder follows the nearest one that was set', () async {
    final settings = Settings();
    settings.setFolderIncluded('/s/anime', false);
    expect(settings.includesFolder('/s/anime/new/CDs'), isFalse);
    expect(settings.includesFolder('/s/anime2'), isTrue);
    settings.setFolderIncluded('/s/anime/ost', true);
    expect(settings.includesFolder('/s/anime/ost/1'), isTrue);
    expect(settings.includesFolder('/s/anime'), isFalse);
    await settings.settled;
    final again = Settings();
    await again.load();
    expect(again.includesFolder('/s/anime/ost'), isTrue);
    expect(again.includesFolder('/s/anime/other'), isFalse);
    again.setFolderIncluded('/s', true);
    expect(again.includesFolder('/s/anime/other'), isTrue);
  });
}

class _LockedSource extends FolderSource {
  _LockedSource(super.folder);

  bool locked = true;

  @override
  Future<ScanRequest> request(Map<String, Song> known) {
    if (locked) throw const NoPermission();
    return Future.value(
      ScanRequest(roots: [root], known: known, pause: Duration.zero),
    );
  }
}
