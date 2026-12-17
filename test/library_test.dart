import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/store.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/library/loudness.dart';
import 'package:nazuna/library/scanner.dart';
import 'package:nazuna/library/search.dart';
import 'package:nazuna/library/song.dart';
import 'package:nazuna/library/sort.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/ui/sections.dart';

import 'support.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('nazuna'));
  tearDown(() => temp.deleteSync(recursive: true));

  void copy(String fixture, String to) {
    final target = File('${temp.path}/$to')..parent.createSync(recursive: true);
    File('test/fixtures/$fixture').copySync(target.path);
  }

  Library library() => Library(
    JsonFile('${temp.path}/cache/library.json'),
    JsonFile('${temp.path}/added.json'),
    FolderSource('${temp.path}/music'),
  );

  Future<void> until(bool Function() done) async {
    final clock = Stopwatch()..start();
    while (!done() && clock.elapsed < const Duration(seconds: 10)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue);
  }

  test('follows symlinks without looping or listing a file twice', () {
    copy('song.flac', 'store/library/one.flac');
    copy('song.mp3', 'store/library/deep/two.mp3');
    copy('cover.png', 'store/library/cover.png');
    Directory('${temp.path}/music').createSync();
    Link('${temp.path}/music/a').createSync('${temp.path}/store/library');
    Link('${temp.path}/music/b').createSync('${temp.path}/store/library/deep');
    Link('${temp.path}/store/library/loop').createSync('${temp.path}/music');
    Link('${temp.path}/music/broken').createSync('/nowhere');
    final result = scanSync(ScanRequest(roots: ['${temp.path}/music']));
    expect(result.songs.map((s) => s.path.substring(temp.path.length)), [
      '/music/a/deep/two.mp3',
      '/music/a/one.flac',
    ]);
  });

  test('a song that comes back keeps the time it was added', () async {
    copy('song.flac', 'music/one.flac');
    final first = library();
    await first.start();
    final added = first.songs.single.added;
    File('${temp.path}/music/one.flac').renameSync('${temp.path}/away.flac');
    await first.scanNow();
    expect(first.songs, isEmpty);
    first.dispose();
    await until(File('${temp.path}/added.json').existsSync);
    File('${temp.path}/away.flac').renameSync('${temp.path}/music/two.flac');
    final second = library();
    addTearDown(second.dispose);
    await second.start();
    expect(second.songs.single.added, added);
  });

  test('leaves files unchanged', () {
    copy('song.flac', 'music/one.flac');
    final file = File('${temp.path}/music/one.flac');
    final before = (file.readAsBytesSync(), file.lastModifiedSync());
    scanSync(ScanRequest(roots: ['${temp.path}/music']));
    expect(file.readAsBytesSync(), before.$1);
    expect(file.lastModifiedSync(), before.$2);
  });

  test('notices added, renamed, relinked, and removed files', () async {
    copy('song.flac', 'v1/one.flac');
    copy('song.mp3', 'v2/one.flac');
    Directory('${temp.path}/music').createSync();
    final link = Link('${temp.path}/music/a')..createSync('${temp.path}/v1');
    final lib = library();
    addTearDown(lib.dispose);
    await lib.start();
    expect(lib.songs, hasLength(1));
    final id = lib.songs.single.id;

    copy('song.ogg', 'music/new.ogg');
    await until(() => lib.songs.length == 2);

    File('${temp.path}/music/new.ogg').renameSync('${temp.path}/music/x.ogg');
    await until(() => lib.byPath('${temp.path}/music/x.ogg') != null);

    link
      ..deleteSync()
      ..createSync('${temp.path}/v2');
    await until(() => lib.byPath('${temp.path}/music/a/one.flac')?.id != id);

    copy('song.opus', 'v2/later.opus');
    await until(() => lib.songs.length == 3);

    File('${temp.path}/music/x.ogg').deleteSync();
    await until(() => lib.songs.length == 2);
  });

  test('shows songs while they are found once access is given', () async {
    const count = 1500;
    for (var i = 0; i < count; i++) {
      copy('song.mp3', 'music/$i.mp3');
    }
    final source = _LockedSource('${temp.path}/music');
    final lib = Library(
      JsonFile('${temp.path}/cache/library.json'),
      JsonFile('${temp.path}/added.json'),
      source,
    );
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
    await until(File('${temp.path}/cache/library.json').existsSync);
    await until(File('${temp.path}/added.json').existsSync);
  });

  test('keeps the songs of a folder that is away for now', () async {
    copy('song.flac', 'disk/one.flac');
    copy('song.mp3', 'disk/deep/two.mp3');
    copy('song.ogg', 'music/here.ogg');
    Link('${temp.path}/music/disk').createSync('${temp.path}/disk');
    final lib = library();
    addTearDown(lib.dispose);
    await lib.start();
    expect(lib.songs, hasLength(3));

    Directory('${temp.path}/disk').renameSync('${temp.path}/away');
    await lib.scanNow();
    expect(lib.songs, hasLength(3));
    Directory('${temp.path}/music').renameSync('${temp.path}/gone');
    await lib.scanNow();
    expect(lib.songs, hasLength(3));

    Directory('${temp.path}/gone').renameSync('${temp.path}/music');
    Link('${temp.path}/music/disk').deleteSync();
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
    final ref = SongRef.of(first.songs.first);
    first.shortest = const Duration(seconds: 1);
    expect(first.songs, isEmpty);
    expect(first.byPath(ref.path), isNull);
    expect(first.resolve(ref)?.path, ref.path);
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
    await until(() => File('${temp.path}/cache/library.json').existsSync());
    final again = library();
    addTearDown(again.dispose);
    await again.start();
    expect(again.songs.single.toJson(), first.songs.single.toJson());
  });

  test('favorites and playlists survive a rename and a retag', () async {
    copy('song.flac', 'music/one.flac');
    copy('song.mp3', 'music/two.mp3');
    final lib = library();
    addTearDown(lib.dispose);
    await lib.start();
    final file = JsonFile('${temp.path}/collections.json');
    final collections = Collections(file);
    for (final song in lib.songs) {
      collections.toggleFavorite(song);
    }
    collections.createPlaylist('Mix', lib.songs);
    await file.settled;

    Directory('${temp.path}/music/moved').createSync();
    File('${temp.path}/music/one.flac')
        .renameSync('${temp.path}/music/moved/renamed.flac');
    // The same audio with other tags.
    File('${temp.path}/music/two.mp3').deleteSync();
    copy('song-v23.mp3', 'music/three.mp3');
    await lib.scanNow();

    final loaded = Collections(JsonFile('${temp.path}/collections.json'));
    await loaded.load();
    expect(lib.songs, hasLength(2));
    expect(lib.songs.every(loaded.isFavorite), isTrue);
    expect(
      loaded.playlists.single.songs.map(lib.resolve).nonNulls.toSet(),
      lib.songs.toSet(),
    );
  });

  test('a favorite survives new audio under the same name', () async {
    copy('song.flac', 'music/one.flac');
    final lib = library();
    addTearDown(lib.dispose);
    await lib.start();
    final collections = Collections(JsonFile('${temp.path}/c.json'))
      ..toggleFavorite(lib.songs.single);
    File('${temp.path}/music/one.flac')
        .renameSync('${temp.path}/music/two.flac');
    await lib.scanNow();
    collections.follow(lib.resolve);
    copy('song.mp3', 'music/two.flac');
    await lib.scanNow();
    expect(collections.isFavorite(lib.songs.single), isFalse);
    collections.follow(lib.resolve);
    expect(collections.isFavorite(lib.songs.single), isTrue);
  });

  test('undo brings playlists back', () {
    final collections = Collections(JsonFile('${temp.path}/c.json'));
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

  test('undo leaves later edits alone', () {
    final collections = Collections(JsonFile('${temp.path}/c.json'));
    final a = song('a');
    final b = song('b');
    final mix = collections.createPlaylist('Mix', [a, b, a]).id;
    List<String> songs() => [
      for (final r in collections.playlist(mix)!.songs) r.id,
    ];

    final unlike = collections.toggleFavorite(a);
    final restore = collections.removeFromPlaylist(mix, {
      collections.playlist(mix)!.songs[2],
    });
    expect(songs(), ['a', 'b']);
    collections.toggleFavorite(b);
    final takeBack = collections.addToPlaylist(mix, [b]);
    final rename = collections.renamePlaylist(mix, 'New');
    unlike();
    expect(collections.favorites.map((r) => r.id), ['b']);
    restore();
    expect(songs(), ['a', 'b', 'a', 'b']);
    takeBack();
    expect(songs(), ['a', 'b', 'a']);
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
      id: title,
      path: '/$title',
      signature: '',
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
      final file = File('${temp.path}/music/tagged.mp3');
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
      expect(Song.fromJson(song.toJson()).artistSort, 'Beatles, The');
    });

    test('copes with empty, symbol, and multi-line names', () {
      expect(letterOf(sortKeyOf('')), '#');
      expect(letterOf(sortKeyOf('「打上花火」')), '#');
      expect(letterOf(sortKeyOf('A\nB')), 'A');
      expect(letterOf(sortKeyOf('っ')), '#');
    });
  });

  test('a folder follows the nearest one that was set', () async {
    final dir = Directory.systemTemp.createTempSync('nazuna');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = JsonFile('${dir.path}/settings.json');
    final settings = Settings(file);
    settings.setFolderIncluded('/s/anime', false);
    expect(settings.includesFolder('/s/anime/new/CDs'), isFalse);
    expect(settings.includesFolder('/s/anime2'), isTrue);
    settings.setFolderIncluded('/s/anime/ost', true);
    expect(settings.includesFolder('/s/anime/ost/1'), isTrue);
    expect(settings.includesFolder('/s/anime'), isFalse);
    await file.settled;
    final again = Settings(JsonFile(file.path));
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
    return super.request(known);
  }
}
