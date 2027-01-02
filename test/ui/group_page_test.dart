import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/song_row.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  final songs = [
    song('A', artist: 'Ann', album: 'First'),
    song('B', artist: 'Ann', album: 'First'),
    song('C', artist: 'Bob', album: 'Second'),
  ];

  Future<void> openAlbum(AppTester app, String name) async {
    await app.start(phone, songs: songs);
    await app.openTab('Albums');
    await app.tap(find.text(name));
  }

  Future<void> openPlaylist(AppTester app) async {
    await app.start(phone, songs: songs);
    app.collections.createPlaylist('Mix', [songs[2], songs[0]]);
    await app.openTab('Playlists');
    await app.tap(find.text('Mix'));
  }

  List<String> queue(AppTester app) => [
    for (final entry in app.player.queue.items) entry.song.title,
  ];

  List<int> playlist(AppTester app) => [
    for (final entry in app.collections.playlists.single.songs) entry.songId,
  ];

  testApp('says whose album it is, and how long', (tester, app) async {
    await openAlbum(app, 'First');
    expect(find.text('Ann · 2 songs · 6:00'), findsOneWidget);
  });

  testApp('says nothing of an artist the album does not name', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: [song('A', album: 'First')]);
    await app.openTab('Albums');
    await app.tap(find.text('First'));
    expect(find.text('1 song · 3:00'), findsOneWidget);
  });

  testApp('plays the songs of an album from the first', (tester, app) async {
    await openAlbum(app, 'First');
    await app.tap(find.widgetWithText(FilledButton, 'Play'));
    expect(queue(app), ['A', 'B']);
    expect(app.player.song!.title, 'A');
    expect(app.player.playing, isTrue);
  });

  testApp('shuffles the songs of an album', (tester, app) async {
    await openAlbum(app, 'First');
    await app.tap(find.widgetWithText(FilledButton, 'Shuffle'));
    expect(queue(app), unorderedEquals(['A', 'B']));
    expect(app.player.queue.shuffle, isTrue);
  });

  testApp('plays on from the song tapped', (tester, app) async {
    await openAlbum(app, 'First');
    await app.tap(find.widgetWithText(SongRow, 'B'));
    expect(queue(app), ['A', 'B']);
    expect(app.player.song!.title, 'B');
  });

  testApp('a search narrows what there is to play', (tester, app) async {
    await openAlbum(app, 'First');
    await app.tap(find.byTooltip('Search'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Search in First'),
      'b',
    );
    await tester.pumpAndSettle();
    await app.tap(find.widgetWithText(FilledButton, 'Play'));
    expect(queue(app), ['B']);
  });

  testApp('a song leaves its playlist, which can be undone', (
    tester,
    app,
  ) async {
    await openPlaylist(app);
    await app.tap(
      find.descendant(
        of: find.widgetWithText(SongRow, 'C'),
        matching: find.byTooltip('More'),
      ),
    );
    await app.tap(find.text('Remove from playlist'));
    expect(playlist(app), [songs[0].id]);
    await app.tap(find.text('Undo'));
    expect(playlist(app), [songs[2].id, songs[0].id]);
  });

  testApp('the handle moves a song in its playlist', (tester, app) async {
    await openPlaylist(app);
    await tester.dragHandle(const [Offset(0, 110)]);
    expect(playlist(app), [songs[0].id, songs[2].id]);
  });

  testApp('a deleted playlist closes its page', (tester, app) async {
    await openPlaylist(app);
    await app.tap(find.byTooltip('Playlist options'));
    await app.tap(find.text('Delete'));
    expect(find.text('New playlist').hitTestable(), findsOneWidget);
  });

  testApp('an album whose files are gone says so', (tester, app) async {
    await openAlbum(app, 'Second');
    app.library.shortest = const Duration(hours: 1);
    await tester.pumpAndSettle();
    expect(find.text('No longer here'), findsOneWidget);
  });
}
