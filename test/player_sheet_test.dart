import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/l10n/app_localizations.dart';
import 'package:nazuna/ui/lyrics_view.dart';
import 'package:nazuna/ui/shell.dart';
import 'package:nazuna/ui/sleep_sheet.dart';
import 'package:nazuna/ui/seek_bar.dart';

import 'ui_support.dart';

void main() {
  testWidgets('a grab halfway through opening carries on from there', (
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
    await stop(tester);
  });

  testWidgets('reversing mid-flight keeps position and velocity', (
    tester,
  ) async {
    final open = await start(tester, const Size(412, 892));
    final shell = tester.state<ShellState>(find.byType(Shell));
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
    await tester.pump(const Duration(seconds: 2));
    await frames(tester, 5);
    expect(open.value, 0);
    await stop(tester);
  });

  testWidgets('a release carries the speed of the finger', (tester) async {
    final open = await start(tester, const Size(412, 892));
    await tester.flingFrom(const Offset(150, 850), const Offset(0, -120), 2000);
    expect(open.velocity, closeTo(2000 / (892 - 74), 0.5));
    expect(open.target, 1);
    await tester.pump(const Duration(seconds: 2));
    await stop(tester);
  });

  testWidgets('emptying the queue brings the library back', (tester) async {
    final open = await start(tester, const Size(412, 892));
    final shell = tester.state<ShellState>(find.byType(Shell));
    shell.sheet.expand();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Artists').hitTestable(), findsNothing);
    while (app.player.queue.items.isNotEmpty) {
      app.player.removeFromQueue(0);
    }
    await tester.pump();
    await tester.pump();
    expect(open.value, 0);
    expect(find.text('Artists').hitTestable(), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a long press on the progress bar seeks on release', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    tester.state<ShellState>(find.byType(Shell)).sheet.expand();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    final jumps = <Duration>[];
    app.player.jumps.listen(jumps.add);
    final bar = find.byType(SeekBar).hitTestable().first;
    final finger = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 300));
    await finger.up();
    await tester.pump();
    expect(jumps, hasLength(1));
    await stop(tester);
  });

  testWidgets('the lines of lyrics show their times while scrolled by hand', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    final lyrics = Lyrics.parse('[00:01.00]One\n[01:05.00]Two')!;
    await tester.pumpWidget(
      MaterialApp(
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
    );
    await frames(tester, 40);
    await tester.drag(find.byType(LyricsView), const Offset(0, -120));
    await frames(tester, 80);
    final flow = find.descendant(
      of: find.byType(LyricsView),
      matching: find.byType(Flow),
    );
    expect(flow, paints..paragraph());
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await frames(tester, 120);
    expect(flow, isNot(paints..paragraph()));
    await stop(tester);
  });

  testWidgets('the sleep timer takes any number of minutes', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    await tester.pump();
    unawaited(showSleepTimer(tester.element(find.byType(TabBar)), app.player));
    await frames(tester, 40);
    await tester.tap(find.byType(Switch));
    expect(app.player.sleepFinishesSong, isTrue);
    await tester.tap(find.text('Custom'));
    await frames(tester, 40);
    await tester.enterText(find.byType(TextField).last, '0');
    await tester.tap(find.text('Start'));
    await frames(tester, 40);
    expect(app.player.sleepAt, isNull);
    await tester.enterText(find.byType(TextField).last, '25');
    await tester.tap(find.text('Start'));
    await frames(tester, 80);
    final left = app.player.sleepAt!.difference(clock.now());
    expect(left.inSeconds, closeTo(25 * 60, 1));
    expect(find.text('Custom'), findsNothing);
    app.player.sleepAfterCurrent();
    unawaited(showSleepTimer(tester.element(find.byType(TabBar)), app.player));
    await frames(tester, 40);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    app.player.cancelSleep();
    await stop(tester);
  });

  testWidgets('reduced motion opens without a spring', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final open = await start(tester, const Size(412, 892));
    tester.state<ShellState>(find.byType(Shell)).sheet.expand();
    await frames(tester, 40);
    expect(open.value, 1);
    expect(open.velocity, 0);
    await stop(tester);
  });
}
