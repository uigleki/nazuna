import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/stats.dart';

import '../support.dart';

void main() {
  late Database database;
  setUp(() => database = memoryDatabase());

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

  test('a change that can not be saved is taken back', () async {
    final a = song('a');
    final b = song('b');
    await database.addSongs([a, b]);
    final collections = Collections(database)..toggleFavorite(a);
    final id = collections.createPlaylist('Mix', [a]).id;
    await database.settled;
    var unsaved = 0;
    collections.unsaved.listen((_) => unsaved++);

    await database.customStatement('PRAGMA query_only = ON');
    collections
      ..toggleFavorite(b)
      ..addToPlaylist(id, [b])
      ..renamePlaylist(id, 'Other');
    expect(collections.isFavorite(b), isTrue);
    await until(() => unsaved == 1);
    expect(collections.favorites, [a.id]);
    expect(collections.playlists.single.name, 'Mix');
    expect(collections.playlists.single.songs.single.songId, a.id);

    await database.customStatement('PRAGMA query_only = OFF');
    collections.addToPlaylist(id, [b]);
    await database.settled;
    final loaded = Collections(database);
    await loaded.load();
    expect(loaded.playlist(id)!.songs.map((e) => e.songId), [a.id, b.id]);
    expect(unsaved, 1);
  });

  test('a change made on one that can not be saved goes with it', () async {
    final a = song('a');
    await database.addSongs([a]);
    final collections = Collections(database);
    await database.customStatement(
      "CREATE TRIGGER t BEFORE INSERT ON playlist_songs BEGIN SELECT RAISE(ABORT, ''); END",
    );
    final id = collections.createPlaylist('Mix', [a]).id;
    collections.renamePlaylist(id, 'Other');
    await collections.unsaved.first;
    expect(collections.playlists, isEmpty);
    collections.createPlaylist('Empty');
    await database.settled;
    final loaded = Collections(database);
    await loaded.load();
    expect(loaded.playlists.single.name, 'Empty');
  });

  test('the history stays when clearing it can not be saved', () async {
    final a = song('a');
    await database.addSongs([a]);
    final stats = PlayStats(database)..save(listen(a));
    await database.customStatement(
      "CREATE TRIGGER t BEFORE DELETE ON plays BEGIN SELECT RAISE(ABORT, ''); END",
    );
    await expectLater(stats.forget(), throwsA(isA<SqliteException>()));
    expect(stats.of(a).plays, 1);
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
}
