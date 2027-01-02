import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/song_row.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  final songs = [
    for (final name in ['A', 'B', 'C']) song(name, album: 'First'),
  ];
  final rows = find.byType(SongRow);
  Finder picked(int count) => find.text('$count selected').hitTestable();

  testApp('a long press that picks a song is felt', (tester, app) async {
    await app.start(phone, songs: songs);
    final felt = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
        return null;
      },
    );
    await app.longPress(rows.first);
    expect(felt, hasLength(1));
  });

  testApp('a long press while picking extends to the song', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: songs);
    await app.longPress(rows.first);
    await app.longPress(rows.at(2));
    expect(picked(3), findsOneWidget);
  });

  testApp('a long press does not pick a song let go of again', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: songs);
    await app.longPress(rows.first);
    await app.tap(rows.at(1));
    await app.tap(rows.first);
    await app.longPress(rows.at(1));
    expect(picked(1), findsOneWidget);
  });

  testApp('the last song can be scrolled clear of the selection bar', (
    tester,
    app,
  ) async {
    await app.start(
      phone,
      songs: [for (var i = 10; i < 40; i++) song('Song $i')],
    );
    await app.longPress(rows.first);
    await tester.fling(rows.at(3), const Offset(0, -2000), 9000);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.widgetWithText(SongRow, 'Song 39')).bottom,
      lessThanOrEqualTo(tester.getRect(picked(1)).top),
    );
  });

  testApp('picked songs are let go of in another section', (tester, app) async {
    await app.start(phone, songs: songs);
    await app.longPress(rows.first);
    await app.openTab('Artists');
    await app.openTab('Songs');
    expect(picked(1), findsNothing);
  });

  testApp('searching a page lets go of the songs picked in it', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: songs);
    await app.openTab('Albums');
    await app.tap(find.text('First'));
    await app.longPress(rows.first);
    await app.tap(find.byTooltip('Search'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Search in First'),
      'b',
    );
    await tester.pumpAndSettle();
    expect(picked(1), findsNothing);
  });

  group('the picked songs', () {
    /// Picks the last two of the three songs, the first of which plays.
    Future<void> pickTwo(AppTester app) async {
      await app.start(phone, songs: songs);
      app.player.queue.setAll([songs.first]);
      await app.longPress(rows.at(1));
      await app.tap(rows.at(2));
    }

    List<String> queue(AppTester app) => [
      for (final entry in app.player.queue.items) entry.song.title,
    ];

    testApp('play next', (tester, app) async {
      await pickTwo(app);
      await app.tap(find.byTooltip('Play next'));
      expect(queue(app), ['A', 'B', 'C']);
      expect(find.text('Plays next'), findsOneWidget);
      expect(picked(2), findsNothing);
    });

    testApp('join the end of the queue', (tester, app) async {
      await pickTwo(app);
      await app.tap(find.byTooltip('Add to queue'));
      expect(queue(app), ['A', 'B', 'C']);
      expect(find.text('Added 2 songs to the queue'), findsOneWidget);
    });

    testApp('play from the menu', (tester, app) async {
      await pickTwo(app);
      await app.tap(find.byTooltip('More').hitTestable().last);
      await app.tap(find.text('Play'));
      expect(app.player.song!.title, 'B');
      expect(queue(app), ['B', 'C']);
    });

    testApp('become favorites, which can be undone', (tester, app) async {
      await pickTwo(app);
      await app.tap(find.byTooltip('More').hitTestable().last);
      await app.tap(find.text('Add to favorites'));
      expect(app.collections.favorites, hasLength(2));
      await app.tap(find.text('Undo'));
      expect(app.collections.favorites, isEmpty);
    });

    testApp('can be all of the list', (tester, app) async {
      await pickTwo(app);
      await app.tap(find.byTooltip('Select all'));
      expect(picked(3), findsOneWidget);
    });

    testApp('leave the playlist they are picked in', (tester, app) async {
      await app.start(phone, songs: songs);
      app.collections.createPlaylist('Mix', [songs[0], songs[1], songs[0]]);
      await app.openTab('Playlists');
      await app.tap(find.text('Mix'));
      await app.longPress(rows.last);
      await app.tap(find.byTooltip('More').hitTestable().last);
      await app.tap(find.text('Remove from playlist'));
      expect(
        [for (final s in app.collections.playlists.single.songs) s.songId],
        [songs[0].id, songs[1].id],
      );
    });
  });
}
