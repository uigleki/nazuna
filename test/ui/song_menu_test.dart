import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/song_row.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  final one = song('One', artist: 'Ann', album: 'First', genres: ['Pop']);
  final two = song('Two', artist: 'Bob', album: 'Second');

  /// Opens the menu of the song called [name] from its row.
  Future<void> openMenu(WidgetTester tester, AppTester app, String name) async {
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(SongRow, name),
        matching: find.byTooltip('More'),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Makes the window of a phone as wide as a desktop's, which lays the whole app out anew.
  Future<void> widen(WidgetTester tester) async {
    tester.view.physicalSize = desktop;
    await tester.pumpAndSettle();
  }

  testApp('plays a song next', (tester, app) async {
    await app.start(phone, songs: [one, song('Other'), two]);
    await openMenu(tester, app, 'Two');
    await app.tap(find.text('Play next'));
    expect(app.player.queue.upcoming!.song.title, 'Two');
  });

  testApp('adds a song to a new playlist', (tester, app) async {
    await app.start(phone, songs: [one]);
    await openMenu(tester, app, 'One');
    await app.tap(find.text('Add to playlist…'));
    await app.tap(find.text('New playlist'));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Mix');
    await app.tap(find.text('Save'));
    final playlist = app.collections.playlists.single;
    expect(playlist.name, 'Mix');
    expect(playlist.songs.single.songId, one.id);
  });

  testApp('takes a favorite back, which can be undone', (tester, app) async {
    await app.start(phone, songs: [one]);
    app.collections.toggleFavorite(one);
    await openMenu(tester, app, 'One');
    await app.tap(find.text('Remove from favorites'));
    expect(app.collections.isFavorite(one), isFalse);
    await app.tap(find.text('Undo'));
    expect(app.collections.isFavorite(one), isTrue);
  });

  testApp('leads to the artist', (tester, app) async {
    await app.start(phone, songs: [one, two]);
    await openMenu(tester, app, 'Two');
    await app.tap(find.widgetWithIcon(ListTile, Icons.person_rounded));
    expect(find.text('1 song · 3:00'), findsOneWidget);
    expect(find.widgetWithText(SongRow, 'One').hitTestable(), findsNothing);
  });

  testApp('leads to no artist or album the library does not have', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: [one]);
    await app.play([song('Elsewhere', artist: 'Nobody', album: 'None')]);
    await app.player.pause();
    await app.openPlayer();
    await app.tap(find.byTooltip('More'));
    expect(find.text('Song info'), findsOneWidget);
    expect(find.byIcon(Icons.person_rounded).hitTestable(), findsNothing);
    expect(find.byIcon(Icons.album_rounded).hitTestable(), findsNothing);
  });

  testApp('the song info leads to a genre', (tester, app) async {
    await app.start(phone, songs: [one, two]);
    await openMenu(tester, app, 'One');
    await app.tap(find.text('Song info'));
    expect(find.text('0 plays, 0 skips'), findsOneWidget);
    await app.tap(find.text('Pop'));
    expect(find.text('1 song · 3:00'), findsOneWidget);
  });

  testApp('opens by a right click', (tester, app) async {
    await app.start(desktop, songs: [one]);
    await tester.tap(find.byType(SongRow), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Play next'), findsOneWidget);
  });

  testApp('opens by a touch beside the dots while there is a mouse', (
    tester,
    app,
  ) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1, 1));
    addTearDown(mouse.removePointer);
    await app.start(desktop, songs: [one, two]);
    final dots = find.descendant(
      of: find.widgetWithText(SongRow, 'Two'),
      matching: find.byIcon(Icons.more_vert_rounded),
    );
    await tester.tapAt(tester.getCenter(dots) + const Offset(0, 18));
    await tester.pumpAndSettle();
    expect(find.text('Play next'), findsOneWidget);
    expect(app.player.song!.title, 'One');
  });

  group('after a change of layout under the menu', () {
    for (final (choice, answer) in const [
      ('Play next', 'Plays next'),
      ('Add to playlist…', 'New playlist'),
      ('Song info', 'Plays'),
    ]) {
      testApp('"$choice" still answers', (tester, app) async {
        await app.start(phone, songs: [one, two]);
        await openMenu(tester, app, 'One');
        await widen(tester);
        await app.tap(find.text(choice));
        expect(find.text(answer).hitTestable(), findsOneWidget);
      });
    }

    testApp('picked songs still join a playlist', (tester, app) async {
      await app.start(phone, songs: [one, two]);
      app.collections.createPlaylist('Mix');
      await app.longPress(find.byType(SongRow).first);
      await app.tap(find.byTooltip('Add to playlist'));
      await widen(tester);
      await app.tap(find.widgetWithText(ListTile, 'Mix'));
      expect(app.collections.playlists.single.songs, hasLength(1));
      expect(find.text('Added to Mix'), findsOneWidget);
    });
  });

  group('on Android', () {
    Future<void> share(WidgetTester tester, AppTester app) async {
      await app.startWithFiles(['song.wav'], onAndroid: true);
      await openMenu(tester, app, 'Wave');
      await app.tap(find.text('Share'));
    }

    testApp('shares the file of a song', (tester, app) async {
      app.answers['share'] = true;
      await share(tester, app);
      expect(app.android.last('share'), {
        'path': app.library.songs.single.path,
      });
      expect(find.text('No longer here'), findsNothing);
    });

    testApp('says so when the file to share is gone', (tester, app) async {
      app.answers['share'] = false;
      await share(tester, app);
      expect(find.text('No longer here'), findsOneWidget);
    });
  });
}
