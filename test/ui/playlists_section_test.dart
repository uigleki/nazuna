import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/library/m3u.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  final songs = [song('One'), song('Two')];

  /// Opens the section on a phone, with the playlists [names].
  Future<void> start(
    WidgetTester tester,
    AppTester app, {
    List<String> names = const [],
  }) async {
    await app.start(phone, songs: songs);
    for (final name in names) {
      app.collections.createPlaylist(name, songs);
    }
    await app.openTab('Playlists');
  }

  List<String> playlists(AppTester app) => [
    for (final playlist in app.collections.playlists) playlist.name,
  ];

  testApp('a new playlist opens with its name', (tester, app) async {
    await start(tester, app);
    await app.tap(find.text('New playlist'));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Mix');
    await app.tap(find.text('Save'));
    expect(playlists(app), ['Mix']);
    expect(find.text('Add songs from their menu.'), findsOneWidget);
  });

  testApp('the enter key saves a name', (tester, app) async {
    await start(tester, app);
    await app.tap(find.text('New playlist'));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Mix');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(playlists(app), ['Mix']);
  });

  testApp('a playlist needs a name', (tester, app) async {
    await start(tester, app);
    await app.tap(find.text('New playlist'));
    await app.tap(find.text('Save'));
    expect(find.text('Cancel'), findsOneWidget);
    expect(playlists(app), isEmpty);
  });

  testApp('the handle of a playlist moves it', (tester, app) async {
    await start(tester, app, names: ['A', 'B']);
    await tester.dragHandle(const [Offset(0, 110)]);
    expect(playlists(app), ['B', 'A']);
  });

  testApp('a search finds playlists by their name', (tester, app) async {
    await start(tester, app, names: ['Morning', 'Night']);
    await tester.enterText(find.byType(TextField), 'ght');
    await tester.pumpAndSettle();
    expect(find.text('Night'), findsOneWidget);
    expect(find.text('Morning'), findsNothing);
  });

  testApp('often skipped songs show once there are some', (tester, app) async {
    await start(tester, app);
    expect(find.text('Often skipped'), findsNothing);
    for (var i = 0; i < 2; i++) {
      app.stats.save(
        listen(songs.first, seconds: 1, ending: PlayEnding.skipped),
      );
    }
    await tester.pumpAndSettle();
    await app.tap(find.text('Often skipped'));
    expect(find.text('1 song · 3:00'), findsOneWidget);
  });

  group('importing a playlist', () {
    Future<void> import(WidgetTester tester, AppTester app, String text) async {
      await start(tester, app);
      app.platform.playlistToOpen = (name: 'Car', text: text, folder: null);
      await app.tap(find.text('Import a playlist'));
    }

    testApp('opens it, and says what was not found', (tester, app) async {
      await import(tester, app, '${songs.last.path}\n/music/gone.flac');
      final playlist = app.collections.playlists.single;
      expect(playlist.name, 'Car');
      expect(playlist.songs.single.songId, songs.last.id);
      expect(
        find.text(
          'Imported Car with 1 song\n'
          '1 song was not found in your library',
        ),
        findsOneWidget,
      );
    });

    testApp('makes none of songs the library lacks', (tester, app) async {
      await import(tester, app, '/music/gone.flac');
      expect(playlists(app), isEmpty);
      expect(
        find.text('None of the songs in Car are in your library'),
        findsOneWidget,
      );
    });
  });

  group('the menu of a playlist', () {
    Future<void> openMenu(WidgetTester tester, AppTester app) async {
      await start(tester, app, names: ['Mix']);
      await app.tap(find.byTooltip('Playlist options'));
    }

    Future<void> widen(WidgetTester tester) async {
      tester.view.physicalSize = desktop;
      await tester.pumpAndSettle();
    }

    testApp('deletes it, which can be undone', (tester, app) async {
      await openMenu(tester, app);
      await app.tap(find.text('Delete'));
      expect(playlists(app), isEmpty);
      await app.tap(find.text('Undo'));
      expect(playlists(app), ['Mix']);
    });

    testApp('renames it, even as the layout changes meanwhile', (
      tester,
      app,
    ) async {
      await openMenu(tester, app);
      await app.tap(find.text('Rename'));
      await widen(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Mix'), 'Other');
      await app.tap(find.text('Save'));
      expect(playlists(app), ['Other']);
      expect(find.text('Renamed to Other'), findsOneWidget);
    });

    testApp('exports it', (tester, app) async {
      await openMenu(tester, app);
      await app.tap(find.text('Export…'));
      expect(app.platform.saved, [writeM3u(songs)]);
    });

    testApp('tells of the export even after a change of layout', (
      tester,
      app,
    ) async {
      await openMenu(tester, app);
      final saving = app.platform.saving = Completer();
      await app.tap(find.text('Export…'));
      await widen(tester);
      saving.complete();
      await tester.pumpAndSettle();
      expect(find.text('Saved Mix'), findsOneWidget);
    });
  });
}
