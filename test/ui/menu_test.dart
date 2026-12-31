import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/song_row.dart';

import '../support.dart';
import '../ui_support.dart';

/// Makes the window of a phone's size as wide as a desktop's, which lays the whole app out anew.
Future<void> widen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  await settle(tester);
}

/// Opens the menu of the only playlist, from the list of them.
Future<void> openPlaylistMenu(WidgetTester tester) async {
  await tester.pump();
  final tab = find.text('Playlists');
  await tester.ensureVisible(tab);
  await settle(tester);
  await tester.tap(tab.hitTestable());
  await settle(tester);
  await tester.tap(find.byTooltip('Playlist options').hitTestable());
  await settle(tester);
}

void main() {
  for (final (choice, shown) in const [
    ('Play next', 'Plays next'),
    ('Add to playlist', 'New playlist'),
    ('Song info', 'Plays'),
  ]) {
    testApp('"$choice" still answers when the layout changed under its menu', (
      tester,
    ) async {
      await start(tester, const Size(412, 892));
      final dots = find.descendant(
        of: find.byType(SongRow),
        matching: find.byIcon(Icons.more_vert_rounded),
      );
      await tester.tap(dots.hitTestable().first);
      await settle(tester);
      await widen(tester);
      final item = find.textContaining(choice);
      await tester.ensureVisible(item);
      await settle(tester);
      await tester.tap(item);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.textContaining(shown), findsWidgets);
    });
  }

  testApp('adds picked songs to a playlist after a change of layout', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    app.collections.createPlaylist('Mix');
    await tester.longPress(find.byType(SongRow).first);
    await settle(tester);
    await tester.tap(find.byTooltip('Add to playlist').hitTestable());
    await settle(tester);
    await widen(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Mix').hitTestable().last);
    await settle(tester);
    expect(app.collections.playlists.single.songs, hasLength(1));
    expect(find.text('Added to Mix'), findsOneWidget);
  });

  testApp('offers to undo a new name after a change of layout', (tester) async {
    await start(tester, const Size(412, 892));
    app.collections.createPlaylist('Mix', app.library.songs);
    await openPlaylistMenu(tester);
    await tester.tap(find.text('Rename'));
    await settle(tester);
    await widen(tester);
    await tester.enterText(find.byType(TextField).last, 'Other');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(app.collections.playlists.single.name, 'Other');
    expect(find.text('Undo'), findsOneWidget);
  });

  testApp('tells of an exported playlist after a change of layout', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    final platform = app.platform as FolderPlatform;
    app.collections.createPlaylist('Mix', app.library.songs);
    await openPlaylistMenu(tester);
    await tester.tap(find.textContaining('Export'));
    await settle(tester);
    await widen(tester);
    // The platform was made in real time
    await tester.runAsync(() async => platform.savePlace.complete(true));
    await settle(tester);
    expect(find.text('Saved Mix'), findsOneWidget);
  });
}
