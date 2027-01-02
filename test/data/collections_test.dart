import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/model/song.dart';

import '../support/data.dart';
import '../support/songs.dart';

void main() {
  final a = song('a');
  final b = song('b');
  final c = song('c');
  late Database database;
  late Collections collections;

  setUp(() async {
    database = memoryDatabase();
    await database.addSongs([a, b, c]);
    collections = Collections(database);
  });

  /// What the next run of the app finds.
  Future<Collections> reloaded() async {
    await database.settled;
    final loaded = Collections(database);
    await loaded.load();
    return loaded;
  }

  List<String> names(Collections collections) => [
    for (final playlist in collections.playlists) playlist.name,
  ];

  List<int> songsOf(Collections collections, int playlist) => [
    for (final entry in collections.playlist(playlist)!.songs) entry.songId,
  ];

  List<int> ids(List<Song> songs) => [for (final song in songs) song.id];

  group('a restart keeps', () {
    test('favorites, the latest first', () async {
      collections
        ..toggleFavorite(a)
        ..toggleFavorite(b);
      expect((await reloaded()).favorites, ids([b, a]));
    });

    test('the songs of a playlist in order, also those twice in it', () async {
      final mix = collections.createPlaylist('Mix', [a, b, a]).id;
      expect(songsOf(await reloaded(), mix), ids([a, b, a]));
    });

    test('the order of playlists', () async {
      collections
        ..createPlaylist('A')
        ..createPlaylist('B')
        ..movePlaylist(0, 1);
      expect(names(await reloaded()), ['B', 'A']);
    });

    test('a playlist gone with its songs', () async {
      collections
        ..createPlaylist('Other', [b])
        ..deletePlaylist(collections.createPlaylist('Mix', [a]).id);
      expect(names(await reloaded()), ['Other']);
      expect(await database.select(database.playlistSongs).get(), hasLength(1));
    });

    test('a playlist whose deletion was undone', () async {
      final mix = collections.createPlaylist('Mix', [a, b, a]).id;
      collections
        ..createPlaylist('Other')
        ..deletePlaylist(mix)();
      final loaded = await reloaded();
      expect(names(loaded), ['Mix', 'Other']);
      expect(songsOf(loaded, mix), ids([a, b, a]));
    });
  });

  group('undo', () {
    test('puts a favorite back where it was', () {
      collections.addFavorites([a, b, c]);
      final before = [...collections.favorites];
      final undo = collections.toggleFavorite(b);
      expect(collections.isFavorite(b), isFalse);
      undo();
      expect(collections.favorites, before);
    });

    test('leaves favorites since alone', () {
      final undo = collections.toggleFavorite(a);
      collections.toggleFavorite(b);
      undo();
      expect(collections.favorites, ids([b]));
    });

    test('moves a playlist back', () {
      collections
        ..createPlaylist('A')
        ..createPlaylist('B')
        ..movePlaylist(0, 1)();
      expect(names(collections), ['A', 'B']);
    });

    test('puts a deleted playlist back before one made since', () {
      final undo = collections.deletePlaylist(
        collections.createPlaylist('Mix').id,
      );
      collections.createPlaylist('Other');
      undo();
      expect(names(collections), ['Mix', 'Other']);
    });

    test('puts a removed song back among those added since', () {
      final mix = collections.createPlaylist('Mix', [a, b, a]).id;
      final undo = collections.removeFromPlaylist(mix, {
        collections.playlist(mix)!.songs.last,
      });
      collections.addToPlaylist(mix, [c]);
      undo();
      expect(songsOf(collections, mix), ids([a, b, a, c]));
    });

    test('takes back only the songs it added', () {
      final mix = collections.createPlaylist('Mix', [a]).id;
      final undo = collections.addToPlaylist(mix, [b]);
      collections.addToPlaylist(mix, [b]);
      undo();
      expect(songsOf(collections, mix), ids([a, b]));
    });

    test('gives a playlist its old name', () {
      final mix = collections.createPlaylist('Mix').id;
      collections.renamePlaylist(mix, 'New')();
      expect(names(collections), ['Mix']);
    });
  });

  group('a change that can not be saved', () {
    test('is taken back, and told of once', () async {
      collections.toggleFavorite(a);
      final mix = collections.createPlaylist('Mix', [a]).id;
      await database.settled;
      var told = 0;
      collections.unsaved.listen((_) => told++);

      await database.customStatement('PRAGMA query_only = ON');
      collections
        ..toggleFavorite(b)
        ..addToPlaylist(mix, [b])
        ..renamePlaylist(mix, 'Other');
      await until(() => told > 0);
      await pumpEventQueue();
      expect(collections.favorites, ids([a]));
      expect(names(collections), ['Mix']);
      expect(songsOf(collections, mix), ids([a]));
      expect(told, 1);
    });

    test('leaves later ones to be saved', () async {
      final mix = collections.createPlaylist('Mix', [a]).id;
      await database.settled;
      await database.customStatement('PRAGMA query_only = ON');
      collections.addToPlaylist(mix, [b]);
      await collections.unsaved.first;
      await database.customStatement('PRAGMA query_only = OFF');
      collections.addToPlaylist(mix, [c]);
      expect(songsOf(await reloaded(), mix), ids([a, c]));
    });

    test('takes those made on it along', () async {
      // Only the songs of a playlist can't be saved
      await database.customStatement(
        "CREATE TRIGGER t BEFORE INSERT ON playlist_songs BEGIN SELECT RAISE(ABORT, ''); END",
      );
      final mix = collections.createPlaylist('Mix', [a]).id;
      collections.renamePlaylist(mix, 'Other');
      await collections.unsaved.first;
      expect(collections.playlists, isEmpty);
      expect((await reloaded()).playlists, isEmpty);
    });
  });
}
