import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode;
import 'package:nazuna/model/repeat_mode.dart';
import 'package:nazuna/ui/player/lyrics_view.dart';
import 'package:nazuna/ui/player/queue_view.dart';

import '../support/app_tester.dart';
import '../support/fakes.dart';
import '../support/songs.dart';

void main() {
  final songs = [
    song('One', artist: 'Ann', album: 'First'),
    song('Two', artist: 'Bob', album: 'Second'),
    song('Ürgh', artist: 'Cat', album: 'Third'),
  ];
  final search = find.byType(TextField);

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool control = false,
  }) async {
    if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testApp('Ctrl and Q quit', (tester, app) async {
    final system = FakeChannel('nazuna/platform');
    await app.start(desktop, songs: songs);
    await press(tester, LogicalKeyboardKey.keyQ, control: true);
    expect(system.calls.single.method, 'quit');
  });

  group('a key', () {
    for (final (what, key, control, read, before, after)
        in <
          (
            String,
            LogicalKeyboardKey,
            bool,
            Object? Function(AppTester),
            Object?,
            Object?,
          )
        >[
          (
            'goes to the next song',
            LogicalKeyboardKey.arrowRight,
            true,
            (app) => app.player.song!.title,
            'One',
            'Two',
          ),
          (
            'seeks forward',
            LogicalKeyboardKey.arrowRight,
            false,
            (app) => app.player.position.inSeconds,
            0,
            5,
          ),
          (
            'lowers the volume',
            LogicalKeyboardKey.arrowDown,
            true,
            (app) => app.player.volume,
            1.0,
            0.95,
          ),
          (
            'mutes',
            LogicalKeyboardKey.keyM,
            false,
            (app) => app.player.volume,
            1.0,
            0.0,
          ),
          (
            'shuffles',
            LogicalKeyboardKey.keyS,
            false,
            (app) => app.player.queue.shuffle,
            false,
            true,
          ),
          (
            'repeats',
            LogicalKeyboardKey.keyR,
            false,
            (app) => app.player.queue.repeat,
            RepeatMode.off,
            RepeatMode.all,
          ),
          (
            'takes the song into the favorites',
            LogicalKeyboardKey.keyF,
            false,
            (app) => app.collections.isFavorite(app.player.song!),
            false,
            true,
          ),
        ]) {
      testApp(what, (tester, app) async {
        await app.start(desktop, songs: songs);
        expect(read(app), before);
        await press(tester, key, control: control);
        expect(read(app), after);
      });
    }

    testApp('plays and pauses', (tester, app) async {
      await app.start(desktop, songs: songs);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(app.player.playing, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(app.player.playing, isFalse);
    });

    testApp('goes to a section', (tester, app) async {
      await app.start(desktop, songs: songs);
      await press(tester, LogicalKeyboardKey.digit3, control: true);
      expect(find.text('Third').hitTestable(), findsWidgets);
    });

    testApp('opens and closes the player', (tester, app) async {
      await app.start(desktop, songs: songs);
      await press(tester, LogicalKeyboardKey.keyP);
      expect(closesPlayer, findsOneWidget);
      await press(tester, LogicalKeyboardKey.keyP);
      expect(closesPlayer, findsNothing);
    });

    testApp('opens the queue beside the cover', (tester, app) async {
      await app.start(desktop, songs: songs);
      await press(tester, LogicalKeyboardKey.keyQ);
      expect(find.byType(QueueView).hitTestable(), findsOneWidget);
    });

    testApp('goes to the search', (tester, app) async {
      await app.start(desktop, songs: songs);
      await press(tester, LogicalKeyboardKey.slash);
      tester.testTextInput.enterText('bob');
      await tester.pumpAndSettle();
      expect(find.text('Two').hitTestable(), findsOneWidget);
      expect(find.text('Ürgh').hitTestable(), findsNothing);
    });

    testApp('types in a text field', (tester, app) async {
      await app.start(desktop, songs: songs);
      await app.tap(search);
      await press(tester, LogicalKeyboardKey.keyM);
      expect(app.player.volume, 1);
    });
  });

  testApp('a wide window always has the queue or the lyrics', (
    tester,
    app,
  ) async {
    await app.startWithFiles(['song.flac'], size: desktop);
    await app.openPlayer();
    await app.lyricsRead();
    await tester.pumpAndSettle();
    final lyrics = find.byType(LyricsView).hitTestable();
    expect(lyrics, findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyL);
    expect(lyrics, findsOneWidget);
  });

  testApp('works again once the window has the focus back', (
    tester,
    app,
  ) async {
    await app.start(desktop, songs: songs);
    void focus(ViewFocusState state) => tester.binding.handleViewFocusChanged(
      ViewFocusEvent(
        viewId: tester.view.viewId,
        state: state,
        direction: ViewFocusDirection.undefined,
      ),
    );
    focus(ViewFocusState.unfocused);
    await tester.pump();
    final manager = FocusManager.instance;
    expect(
      manager.primaryFocus,
      manager.rootScope,
      reason: 'the menu of the tray has the focus',
    );
    focus(ViewFocusState.focused);
    await tester.pump();
    await press(tester, LogicalKeyboardKey.keyM);
    expect(app.player.volume, 0);
  });

  group('Escape', () {
    testApp('leaves the search to the shortcuts', (tester, app) async {
      await app.start(desktop, songs: songs);
      await app.tap(search);
      await press(tester, LogicalKeyboardKey.escape);
      await press(tester, LogicalKeyboardKey.keyM);
      expect(app.player.volume, 0);
    });

    testApp('ends the search of a page and not that of the home', (
      tester,
      app,
    ) async {
      await app.start(desktop, songs: songs);
      await app.tap(find.text('Artists'));
      await tester.enterText(search, 'bob');
      await tester.pumpAndSettle();
      await app.tap(find.text('Bob').first);
      await app.tap(find.byTooltip('Search'));
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.text('Search in Bob'), findsNothing);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.widgetWithText(TextField, 'bob'), findsOneWidget);
    });
  });

  testApp('the input method is on only while a text field has the focus', (
    tester,
    app,
  ) async {
    await app.start(desktop, songs: songs);
    expect(app.platform.inputMethod, isFalse);
    await app.tap(search);
    expect(app.platform.inputMethod, isTrue);
    await press(tester, LogicalKeyboardKey.escape);
    expect(app.platform.inputMethod, isFalse);
  });
}
