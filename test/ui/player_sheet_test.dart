import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/l10n/app_localizations.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/ui/equalizer_bars.dart';
import 'package:nazuna/ui/l10n.dart';
import 'package:nazuna/ui/player/controls.dart';
import 'package:nazuna/ui/player/lyrics_view.dart';
import 'package:nazuna/ui/player/queue_view.dart';
import 'package:nazuna/ui/player/seek_bar.dart';
import 'package:nazuna/ui/player/sleep_sheet.dart';
import 'package:provider/provider.dart';

import '../ui_support.dart';

void main() {
  testApp('the bars wait behind the player, and go on once it looks closed', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), playing: true);
    await settle(tester);
    final sheet = shellOf(tester).sheet;
    final bars = find.descendant(
      of: find.byType(EqualizerBars, skipOffstage: false),
      matching: find.byType(CustomPaint, skipOffstage: false),
    );
    var beats = 0;
    void beat() => beats++;
    final painter = tester.widget<CustomPaint>(bars).painter!
      ..addListener(beat);
    Future<int> during(Duration time) async {
      beats = 0;
      await tester.pump(time);
      return beats;
    }

    expect(await during(const Duration(seconds: 1)), greaterThan(10));
    sheet.expand();
    await settle(tester);
    expect(await during(const Duration(seconds: 1)), 0);

    sheet.collapse();
    await tester.pump();
    beats = 0;
    while (sheet.open.value >= 0.03) {
      expect(beats, 0);
      await tester.pump(const Duration(milliseconds: 8));
    }
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 8));
    }
    expect(beats, greaterThan(0));
    expect(sheet.open.isMoving, isTrue);
    painter.removeListener(beat);
  });

  testApp('a grab halfway through opening carries on from there', (
    tester,
  ) async {
    final open = await start(tester, const Size(412, 892));
    await tester.tapAt(const Offset(150, 850));
    await frames(tester, 14);
    final caught = open.value;
    expect(caught, inExclusiveRange(0.2, 0.9));
    expect(open.velocity, greaterThan(0));

    final finger = await tester.startGesture(const Offset(200, 600));
    await frames(tester, 10);
    expect(open.value, closeTo(caught, 0.02), reason: 'held still');

    // Past the distance that tells a drag from a tap
    await finger.moveBy(const Offset(0, kTouchSlop + 1));
    final from = open.value;
    await finger.moveBy(const Offset(0, 82));
    await tester.pump();
    final travel = 892 - 64 - 10;
    expect(open.value, closeTo(from - 82 / travel, 0.001), reason: '1:1');
    await finger.cancel();
  });

  testApp('reversing mid-flight keeps position and velocity', (tester) async {
    final open = await start(tester, const Size(412, 892));
    final shell = shellOf(tester);
    shell.sheet.expand();
    await frames(tester, 12);
    final (value, velocity) = (open.value, open.velocity);
    expect(velocity, greaterThan(1));
    shell.sheet.collapse();
    expect(open.value, value);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(open.velocity, closeTo(velocity, velocity * 0.25));
    expect(open.value, greaterThan(value), reason: 'still carried upward');
    await settle(tester);
    await frames(tester, 5);
    expect(open.value, 0);
  });

  testApp('a release carries the speed of the finger', (tester) async {
    final open = await start(tester, const Size(412, 892));
    await tester.flingFrom(const Offset(150, 850), const Offset(0, -120), 2000);
    expect(open.velocity, closeTo(2000 / (892 - 74), 0.5));
    expect(open.target, 1);
    await settle(tester);
  });

  testApp('emptying the queue brings the library back', (tester) async {
    final open = await start(tester, const Size(412, 892));
    final shell = shellOf(tester);
    shell.sheet.expand();
    await settle(tester);
    expect(find.text('Artists').hitTestable(), findsNothing);
    while (app.player.queue.items.isNotEmpty) {
      app.player.removeFromQueue(0);
    }
    await tester.pump();
    await tester.pump();
    expect(open.value, 0);
    expect(find.text('Artists').hitTestable(), findsOneWidget);
  });

  testApp('a phone swipes between the queue, the cover, and the lyrics', (
    tester,
  ) async {
    final open = await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    final shell = shellOf(tester);
    shell.sheet.expand();
    await settle(tester);
    await lyricsRead(tester);
    final song = app.player.song;
    final queue = find.byType(QueueView).hitTestable();
    final lyrics = find.byType(LyricsView).hitTestable();
    Future<void> swipe(double by) async {
      await tester.timedDragFrom(
        const Offset(200, 300),
        Offset(by, 0),
        const Duration(milliseconds: 200),
      );
      await settle(tester);
    }

    expect(queue, findsNothing);
    await swipe(250);
    expect(queue, findsOneWidget);
    await swipe(250);
    expect(queue, findsOneWidget, reason: 'nothing further left');
    await swipe(-250);
    expect(queue, findsNothing);
    expect(shell.sheet.page, PlayerPage.cover);
    await swipe(-250);
    expect(lyrics, findsOneWidget);
    expect(app.player.song, song, reason: 'pages turn, not songs');

    shell.sheet.collapse();
    await settle(tester);
    expect(open.value, 0);
    shell.sheet.expand();
    await settle(tester);
    expect(lyrics, findsOneWidget, reason: 'opens where it was left');
  });

  testApp('what turns with the page is laid out only once', (tester) async {
    await start(tester, const Size(360, 788));
    await lyricsRead(tester);
    final sheet = shellOf(tester).sheet;
    sheet
      ..page = PlayerPage.cover
      ..expand();
    await settle(tester);
    for (final (page, view) in [
      (PlayerPage.lyrics, LyricsView),
      (PlayerPage.queue, QueueView),
    ]) {
      sheet.page = page;
      final sizes = <BoxConstraints>{};
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 8));
        final shown = find.byType(view);
        if (shown.evaluate().isEmpty) continue;
        sizes.add(tester.renderObject<RenderBox>(shown).constraints);
      }
      expect(sizes, hasLength(1), reason: page.name);
      sheet.page = PlayerPage.cover;
      await settle(tester);
    }
  });

  testApp('a page swipe cut short leaves no half-turned page', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    final shell = shellOf(tester);
    shell.sheet.expand();
    await settle(tester);
    final more = find.byTooltip('More').hitTestable();
    final rest = tester.getCenter(more);

    Future<void> hold(Future<void> Function() cut) async {
      final finger = await tester.startGesture(const Offset(300, 300));
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(-16, 0));
        await tester.pump();
      }
      expect(tester.getCenter(more).dx, lessThan(rest.dx - 80));
      await cut();
      await settle(tester);
      await finger.up();
      await settle(tester);
    }

    await hold(() async => shell.sheet.collapse());
    shell.sheet.expand();
    await settle(tester);
    expect(tester.getCenter(more), rest);

    await hold(() async => tester.view.physicalSize = const Size(892, 412));
    tester.view.physicalSize = const Size(412, 892);
    await settle(tester);
    expect(tester.getCenter(more), rest);
  });

  testApp('the cover leads to the lyrics, and the next song to the queue', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    final shell = shellOf(tester);
    shell.sheet.expand();
    await settle(tester);
    await tester.tapAt(const Offset(200, 300));
    await settle(tester);
    expect(shell.sheet.page, PlayerPage.lyrics);
    expect(find.byTooltip('Close player').hitTestable(), findsOneWidget);
    // The small cover
    await tester.tapAt(const Offset(40, 850));
    await settle(tester);
    expect(shell.sheet.page, PlayerPage.cover);
    await tester.tap(find.byTooltip('Queue').hitTestable());
    await settle(tester);
    expect(find.byType(QueueView).hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Remove').hitTestable().last);
    await tester.pump();
    expect(app.player.queue.items, hasLength(1));
  });

  testApp('a wide window always has the queue or the lyrics', (tester) async {
    await start(tester, const Size(1180, 760));
    app.settings.language = 'en';
    final shell = shellOf(tester);
    shell.sheet.expand();
    await lyricsRead(tester);
    await settle(tester);
    expect(find.byType(LyricsView).hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await settle(tester);
    expect(find.byType(LyricsView).hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await settle(tester);
    expect(find.byType(QueueView).hitTestable(), findsOneWidget);
    expect(app.settings.playerPage, PlayerPage.queue);
  });

  testApp('a song without lyrics says so, once they have been looked for', (
    tester,
  ) async {
    await start(tester, const Size(1180, 760));
    app.settings.language = 'en';
    shellOf(tester).sheet.expand();
    await tester.runAsync(() => File(app.library.songs.last.path).delete());
    await app.player.next();
    await tester.pump();
    expect(app.lyrics.missing, isFalse);
    await lyricsRead(tester);
    await settle(tester);
    expect(app.lyrics.missing, isTrue);
    expect(find.text('No lyrics').hitTestable(), findsOneWidget);
    expect(find.byType(QueueView), findsNothing);
  });

  testApp('the volume slider unfolds for the mouse', (tester) async {
    await start(tester, const Size(1180, 760));
    shellOf(tester).sheet.expand();
    await settle(tester);
    final control = find.byWidgetPredicate(
      (w) => w is VolumeControl && w.folds,
    );
    final slider = find
        .descendant(of: control, matching: find.byType(Slider))
        .hitTestable();
    expect(slider, findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(control));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(control) + const Offset(1, 0));
    await settle(tester);
    expect(slider, findsOneWidget);
  });

  testApp('a speed other than normal shows on the player', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    shellOf(tester).sheet.expand();
    await settle(tester);
    await tester.tap(find.byIcon(Icons.more_vert_rounded).hitTestable());
    await settle(tester);
    await tester.tap(find.text('Playback speed'));
    await settle(tester);
    await tester.tap(find.text('1.25×'));
    await settle(tester);
    expect(app.player.speed, 1.25);
    await tester.tapAt(const Offset(200, 100));
    await settle(tester);
    await tester.tap(find.text('1.25×').hitTestable());
    await settle(tester);
    await tester.tap(find.text('1×'));
    await settle(tester);
    await tester.tapAt(const Offset(200, 100));
    await settle(tester);
    expect(app.player.speed, 1);
    expect(find.text('1×'), findsNothing);
  });

  testApp('a running sleep timer shows on the player', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    shellOf(tester).sheet.expand();
    await settle(tester);
    expect(find.text('25 min'), findsNothing);
    app.player.sleepIn(const Duration(minutes: 25));
    await tester.pump();
    await tester.tap(find.text('25 min').hitTestable());
    await settle(tester);
    await tester.tap(find.text('Turn off'));
    await settle(tester);
    expect(app.player.sleepAt, isNull);
    expect(find.text('25 min'), findsNothing);
  });

  testApp('a long press on the progress bar seeks on release', (tester) async {
    await start(tester, const Size(412, 892));
    shellOf(tester).sheet.expand();
    await settle(tester);
    final jumps = <Duration>[];
    app.player.jumps.listen(jumps.add);
    final bar = find.byType(SeekBar).hitTestable().first;
    final finger = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 300));
    await finger.up();
    await tester.pump();
    expect(jumps, hasLength(1));
  });

  testApp('the lines of lyrics show their times while scrolled by hand', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    final lyrics = Lyrics.parse('[00:01.00]One\n[01:05.00]Two')!;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app.artwork,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Material(
            child: LyricsView(
              song: app.library.songs.first,
              lyrics: lyrics,
              player: app.player,
              style: const TextStyle(fontSize: 24),
              plainStyle: const TextStyle(fontSize: 16),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    await tester.drag(find.byType(LyricsView), const Offset(0, -120));
    await settle(tester);
    final flow = find.descendant(
      of: find.byType(LyricsView),
      matching: find.byType(Flow),
    );
    expect(flow, paints..paragraph());
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await settle(tester);
    expect(flow, isNot(paints..paragraph()));
  });

  testApp('the sleep timer takes any number of minutes', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    await tester.pump();
    unawaited(showSleepTimer(tester.element(find.byType(TabBar)), app.player));
    await settle(tester);
    await tester.tap(find.byType(Switch));
    expect(app.player.sleepFinishesSong, isTrue);
    await tester.tap(find.text('Custom'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, '0');
    await tester.tap(find.text('Start'));
    await settle(tester);
    expect(app.player.sleepAt, isNull);
    await tester.enterText(find.byType(TextField).last, '25');
    await tester.tap(find.text('Start'));
    await settle(tester);
    final left = app.player.sleepAt!.difference(clock.now());
    expect(left.inSeconds, closeTo(25 * 60, 1));
    expect(find.text('Custom'), findsNothing);
    app.player.sleepAfterCurrent();
    unawaited(showSleepTimer(tester.element(find.byType(TabBar)), app.player));
    await settle(tester);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    app.player.cancelSleep();
  });

  testApp('reduced motion opens without a spring', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final open = await start(tester, const Size(412, 892));
    shellOf(tester).sheet.expand();
    await settle(tester);
    expect(open.value, 1);
    expect(open.velocity, 0);
  });

  testApp('the player leaves the edges to the system', (tester) async {
    await start(tester, const Size(412, 892));
    tester.view.systemGestureInsets = const FakeViewPadding(
      left: 30,
      right: 30,
      bottom: 32,
    );
    await settle(tester);
    final sheet = shellOf(tester).sheet;
    final song = app.player.song;
    await tester.dragFrom(const Offset(390, 850), const Offset(-250, 0));
    await tester.dragFrom(const Offset(200, 870), const Offset(0, -400));
    await settle(tester);
    expect(app.player.song, song);
    expect(sheet.isOpen, isFalse);

    sheet.expand();
    await settle(tester);
    await tester.dragFrom(const Offset(385, 300), const Offset(-250, 0));
    await settle(tester);
    expect(sheet.page, PlayerPage.cover);
  });

  testApp('the handle in the queue moves songs, and turns the page', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), copies: 4);
    final sheet = shellOf(tester).sheet;
    sheet.expand();
    sheet.page = PlayerPage.queue;
    await settle(tester);
    List<Object> order() => [...app.player.queue.items];

    final before = order();
    await dragHandle(tester, const [Offset(0, 110)]);
    final moved = order();
    expect(moved, isNot(before));
    expect(sheet.page, PlayerPage.queue);
    await dragHandle(tester, const [Offset(-250, 20)]);
    expect(order(), moved);
    expect(sheet.page, PlayerPage.cover);
  });
}
