import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/colors.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/ui/player/controls.dart';
import 'package:nazuna/ui/player/full_player.dart';
import 'package:nazuna/ui/player/lyrics_line.dart';
import 'package:nazuna/ui/player/lyrics_motion.dart';
import 'package:nazuna/ui/player/lyrics_view.dart';
import 'package:nazuna/ui/player/seek_bar.dart';
import 'package:nazuna/ui/player/sleep_sheet.dart';
import 'package:nazuna/ui/theme.dart';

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

  testApp('a song of unknown length stays where it is', (tester) async {
    await pumpPart(tester, SeekBar.new);
    final endless = song('endless', duration: Duration.zero);
    await tester.runAsync(() => database.addSongs([endless]));
    await app.player.playSongs([endless]);
    final jumps = <Duration>[];
    app.player.jumps.listen(jumps.add);
    await tester.pump();
    await tester.tap(find.byType(SeekBar));
    await tester.pump();
    expect(jumps, isEmpty);
  });

  testApp('shuffle and repeat show and tell whether they are on', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final brightness in Brightness.values) {
      await pumpPart(
        tester,
        () => Theme(
          data: appTheme(neutralScheme(brightness)),
          child: const Row(children: [ShuffleButton(), RepeatButton()]),
        ),
      );
      app.player.shuffle = false;
      await settle(tester);
      for (final (button, icons) in [
        (ShuffleButton, [Icons.shuffle_rounded, Icons.shuffle_rounded]),
        (
          RepeatButton,
          [
            Icons.repeat_rounded,
            Icons.repeat_rounded,
            Icons.repeat_one_rounded,
          ],
        ),
      ]) {
        final dot = find.descendant(
          of: find.byType(button),
          matching: find.byType(Transform),
        );
        final colors = <Color?>[];
        for (final (i, icon) in icons.indexed) {
          final shown = find.descendant(
            of: find.byType(button),
            matching: find.byIcon(icon),
          );
          colors.add(tester.widget<Icon>(shown).color);
          expect(
            tester.widget<Transform>(dot).transform.storage[0],
            closeTo(i == 0 ? 0 : 1, 0.01),
          );
          expect(
            tester.getSemantics(find.byType(button)),
            isSemantics(isSelected: i > 0),
          );
          await tester.tap(find.byType(button));
          await settle(tester);
        }
        expect(colors[1], isNot(colors[0]));
        expect(colors.last, colors[1]);
      }
    }
    semantics.dispose();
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

  testApp('lyrics fill a view that grows before they are all laid out', (
    tester,
  ) async {
    final height = ValueNotifier(200.0);
    addTearDown(height.dispose);
    final lyrics = Lyrics.parse(
      [for (var i = 0; i < 60; i++) '[00:$i.00]Line $i'].join('\n'),
    )!;
    final semantics = tester.ensureSemantics();
    await pumpPart(
      tester,
      () => ValueListenableBuilder(
        valueListenable: height,
        builder: (_, height, _) => SizedBox(
          height: height,
          child: LyricsView(
            // Starts over, as the part has been shown for a while
            key: ValueKey(height == 200),
            song: song('a'),
            lyrics: lyrics,
            style: const TextStyle(fontSize: 24),
            plainStyle: const TextStyle(fontSize: 16),
          ),
        ),
      ),
    );
    height.value = 100;
    await tester.pump();
    expect(find.text('0:09'), findsNothing);
    height.value = 700;
    await tester.pump();
    expect(find.text('0:09'), findsOneWidget);
    await frames(tester, 60);
    expect(find.bySemanticsLabel('Line 59'), findsOneWidget);
    semantics.dispose();
  });

  testApp('a tap that stops gliding lyrics does not seek', (tester) async {
    await pumpPart(
      tester,
      () => LyricsView(
        song: song('a'),
        lyrics: Lyrics.parse(
          [for (var i = 0; i < 60; i++) '[00:$i.00]$i'].join('\n'),
        )!,
        style: const TextStyle(fontSize: 24),
        plainStyle: const TextStyle(fontSize: 16),
      ),
    );
    await settle(tester);
    final lyrics = find.byType(LyricsView);
    await tester.fling(lyrics, const Offset(0, -200), 2000);
    await frames(tester, 10);
    await tester.tap(lyrics);
    await settle(tester);
    expect(app.player.position, Duration.zero);
    await tester.tap(lyrics);
    await settle(tester);
    expect(app.player.position, greaterThan(Duration.zero));
    await app.player.pause();
  });

  group('the lyrics', () {
    late LyricsMotion motion;
    late Ticker ticker;

    Future<void> open(
      WidgetTester tester, {
      Duration at = Duration.zero,
    }) async {
      await pumpPart(tester, () => const SizedBox());
      final long = song('long', duration: const Duration(minutes: 5));
      await tester.runAsync(() => database.addSongs([long]));
      await app.player.playSongs([long]);
      await app.player.pause();
      await app.player.seek(at);
      motion =
          LyricsMotion(
            _Vsync((onTick) => ticker = tester.createTicker(onTick)),
            lyrics: Lyrics.parse(
              [
                for (var i = 0; i < 100; i++)
                  '[0${i ~/ 60}:${'${i % 60}'.padLeft(2, '0')}.00]$i',
              ].join('\n'),
            )!,
            player: app.player,
            locale: null,
          )..layOut(
            const Size(400, 800),
            style: const TextStyle(fontSize: 24),
            scaler: TextScaler.noScaling,
            direction: TextDirection.ltr,
            pixelRatio: 1,
          );
      addTearDown(motion.dispose);
    }

    /// Checks that the lines only jump unseen, and returns how often they were hidden.
    Future<int> watch(WidgetTester tester) async {
      var hidden = 0;
      for (var i = 0; i < 60; i++) {
        final before = motion.lines.first.y;
        await tester.pump(const Duration(milliseconds: 16));
        if ((motion.lines.first.y - before).abs() > 200) {
          expect(motion.presence, 0);
        }
        if (motion.presence == 0) hidden++;
      }
      return hidden;
    }

    /// Checks that each line follows right below the one before it.
    void expectInOrder(Iterable<LineMotion> lines) {
      var y = lines.first.y;
      for (final line in lines) {
        expect(line.y, closeTo(y, 0.1));
        y += line.height;
      }
    }

    testApp('are laid out from those in view, which stay where they are', (
      tester,
    ) async {
      await open(tester, at: const Duration(seconds: 50));
      final shown = motion.lines.where((line) => !line.empty).toList();
      expect(shown.length, lessThan(30));
      expect(shown.first.y, lessThanOrEqualTo(0));
      expect(shown.last.y + shown.last.height, greaterThanOrEqualTo(800));
      expectInOrder(shown);

      final places = [for (final line in shown) line.y];
      for (var i = 0; motion.lines.any((line) => line.empty); i++) {
        expect(i, lessThan(30));
        await tester.pump(const Duration(milliseconds: 8));
        expect([for (final line in shown) line.y], places);
      }
      expectInOrder(motion.lines);
      await settle(tester);
    });

    testApp('are all there for a hand that takes them at once', (tester) async {
      await open(tester, at: const Duration(seconds: 50));
      motion
        ..grab()
        ..dragBy(-1000);
      expect(motion.lines.where((line) => line.empty), isEmpty);
      expectInOrder(motion.lines);
      motion.letGo(0);
      await settle(tester);
    });

    testApp('fill the view at once after a jump with reduced motion', (
      tester,
    ) async {
      await open(tester, at: const Duration(seconds: 30));
      motion.calm = true;
      final last = motion.lines.lastIndexWhere((line) => !line.empty);
      await app.player.seek(Duration(seconds: last));
      await tester.pump(const Duration(milliseconds: 8));
      await tester.pump(const Duration(milliseconds: 8));
      expect(motion.lines[last].y, closeTo(800 * 0.3, 0.1));
      final end = motion.lines.lastWhere((line) => !line.empty);
      expect(end.y + end.height, greaterThanOrEqualTo(800));
      await settle(tester);
    });

    testApp('are laid out as far as the song jumps', (tester) async {
      await open(tester, at: const Duration(seconds: 10));
      await app.player.seek(const Duration(seconds: 90));
      await frames(tester, 250);
      expectInOrder(motion.lines);
      expect(motion.lines[90].y, closeTo(800 * 0.3, 0.1));
    });

    testApp('fade over a long way back to the current line', (tester) async {
      await open(tester);
      final rest = motion.lines.first.y;
      motion
        ..grab()
        ..dragBy(-3000);
      await settle(tester);
      motion.follow();
      expect(await watch(tester), 1);
      await settle(tester);
      expect(motion.presence, 1);
      expect(motion.lines.first.y, closeTo(rest, 0.1));
    });

    testApp('give way past their end, and spring back', (tester) async {
      await open(tester);
      motion.grab();
      double pull(double by) {
        final before = motion.lines.first.y;
        motion.dragBy(by);
        return motion.lines.first.y - before;
      }

      while (pull(20) > 19) {}
      final slow = pull(20);
      expect(slow, inExclusiveRange(0, 19));
      expect(pull(200), lessThan(200 * 0.55));
      final stretched = motion.lines.first.y;
      motion.letGo(0);
      await settle(tester);
      expect(motion.lines.first.y, closeTo(400, 0.5));
      expect(stretched, greaterThan(420));
      expect(motion.following.value, isFalse);

      motion
        ..grab()
        ..letGo(3000);
      var furthest = 0.0;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        furthest = math.max(furthest, motion.lines.first.y);
      }
      expect(furthest, inExclusiveRange(410, 600));
      expect(motion.lines.first.y, closeTo(400, 0.5));
      ticker.stop();
    });

    testApp('follow the finger from wherever they are caught past their end', (
      tester,
    ) async {
      await open(tester);
      motion
        ..layOut(
          const Size(400, 260),
          style: const TextStyle(fontSize: 24),
          scaler: TextScaler.noScaling,
          direction: TextDirection.ltr,
          pixelRatio: 1,
        )
        ..grab()
        ..letGo(8000);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        motion.touch();
        final before = motion.lines.first.y;
        motion.dragBy(-10);
        expect(before - motion.lines.first.y, inInclusiveRange(1, 10.01));
        motion.letGo(8000);
      }
      ticker.stop();
    });

    testApp('follow the song again once back at its last line', (tester) async {
      await open(tester);
      await app.player.seek(const Duration(seconds: 99));
      await settle(tester);
      motion
        ..grab()
        ..dragBy(-150);
      expect(motion.following.value, isFalse);
      motion.letGo(-200);
      await frames(tester, 200);
      expect(motion.following.value, isTrue);
      expect(motion.lines.last.y, closeTo(240, 0.5));
    });

    testApp('fade over a long seek', (tester) async {
      await open(tester);
      await app.player.seek(const Duration(seconds: 80));
      expect(await watch(tester), 1);
      await settle(tester);
      expect(motion.lines[80].y, closeTo(240, 0.1));
    });

    testApp('stay in sight while a key is held to seek', (tester) async {
      await open(tester);
      var hidden = 0;
      for (var i = 0; i < 19; i++) {
        unawaited(app.player.seek(Duration(seconds: (i + 1) * 5)));
        await tester.pump(const Duration(milliseconds: 33));
        if (motion.presence < 1) hidden++;
      }
      ticker.stop();
      expect(hidden, 0);
    });

    testApp('are in place at once when they come back into view', (
      tester,
    ) async {
      await open(tester);
      ticker.muted = true;
      await app.player.seek(const Duration(seconds: 80));
      await tester.pump(const Duration(seconds: 1));
      ticker.muted = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(motion.presence, 1);
      expect(motion.lines[80].y, closeTo(240, 0.1));
      ticker.stop();
    });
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

class _Vsync implements TickerProvider {
  _Vsync(this._create);

  final Ticker Function(TickerCallback) _create;

  @override
  Ticker createTicker(TickerCallback onTick) => _create(onTick);
}
