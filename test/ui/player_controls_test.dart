import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/ui/player/controls.dart';
import 'package:nazuna/ui/player/full_player.dart';
import 'package:nazuna/ui/player/lyrics_view.dart';
import 'package:nazuna/ui/player/seek_bar.dart';
import 'package:nazuna/ui/player/sleep_sheet.dart';

import '../support.dart';
import '../ui_support.dart';

void main() {
  testApp('the wheel over the volume bar changes the volume', (tester) async {
    await pumpPart(tester, VolumeControl.new);
    app.player.setVolume(0.5);
    await tester.pump();
    final pointer = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(find.byType(Slider)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
    expect(app.player.volume, 0.4);
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
    expect(app.player.volume, 0.5);
    for (var i = 0; i < 10; i++) {
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 50)));
    }
    expect(app.player.volume, 0);
  });

  testApp('the volume slider unfolds for the mouse', (tester) async {
    await pumpPart(tester, () => const VolumeControl(folds: true));
    final slider = find.byType(Slider).hitTestable();
    expect(slider, findsNothing);
    final at = tester.getCenter(find.byType(IconButton));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(at);
    await settle(tester);
    expect(slider, findsOneWidget);
  });

  testApp('a running sleep timer shows on the player', (tester) async {
    await pumpPart(tester, FullSeekBar.new);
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

  testApp('the times beside the bar have room for a longer song', (
    tester,
  ) async {
    await pumpPart(tester, () => const SeekBar(inlineTimes: true));
    double room() => tester
        .getSize(
          find.ancestor(of: find.text('0:00'), matching: find.byType(SizedBox)),
        )
        .width;
    final before = room();
    final long = song('long', duration: const Duration(hours: 1));
    await tester.runAsync(() => database.addSongs([long]));
    await app.player.playSongs([long]);
    await app.player.pause();
    await tester.pump();
    expect(find.text('1:00:00'), findsOneWidget);
    expect(room(), greaterThan(before));
  });

  testApp('a long press on the progress bar seeks on release', (tester) async {
    await pumpPart(tester, SeekBar.new);
    final jumps = <Duration>[];
    app.player.jumps.listen(jumps.add);
    final bar = find.byType(SeekBar);
    final finger = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 300));
    await finger.up();
    await tester.pump();
    expect(jumps, hasLength(1));
  });

  testApp('the lines of lyrics show their times while scrolled by hand', (
    tester,
  ) async {
    await pumpPart(
      tester,
      () => LyricsView(
        song: song('a'),
        lyrics: Lyrics.parse('[00:01.00]One\n[01:05.00]Two')!,
        style: const TextStyle(fontSize: 24),
        plainStyle: const TextStyle(fontSize: 16),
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
    await pumpPart(tester, () => const Text('page'));
    Future<void> open() async {
      unawaited(showSleepTimer(tester.element(find.text('page'))));
      await settle(tester);
    }

    await open();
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
    await open();
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    app.player.cancelSleep();
  });
}
