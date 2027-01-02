import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/ui/player/lyrics_line.dart';
import 'package:nazuna/ui/player/lyrics_motion.dart';
import 'package:provider/provider.dart';

import '../../support/app_tester.dart';
import '../../support/songs.dart';

const _view = Size(400, 800);

/// Where the current line comes to rest.
final _anchor = _view.height * 0.3;

/// As far as the ends of the lyrics can be scrolled by hand.
final _middle = _view.height / 2;

void main() {
  /// The motion of a hundred lines, one for every second of a song that is paused at [at].
  Future<LyricsMotion> open(
    WidgetTester tester,
    AppTester app, {
    int at = 0,
  }) async {
    await app.showPart(_Host.new);
    await app.play([song('long', duration: const Duration(minutes: 5))]);
    await app.player.pause();
    await app.player.seek(Duration(seconds: at));
    return tester.state<_HostState>(find.byType(_Host)).open();
  }

  /// Checks that each line follows right below the one before it.
  void expectInOrder(Iterable<LineMotion> lines) {
    var y = lines.first.y;
    for (final line in lines) {
      expect(line.y, closeTo(y, 0.1));
      y += line.height;
    }
  }

  /// Checks that the lines only jump while they can't be seen, which they have to do once.
  Future<void> expectOneLeap(WidgetTester tester, LyricsMotion motion) async {
    var hidden = 0;
    for (var i = 0; i < 60; i++) {
      final before = motion.lines.first.y;
      await tester.pump(const Duration(milliseconds: 16));
      if ((motion.lines.first.y - before).abs() > _view.height / 4) {
        expect(motion.presence, 0);
      }
      if (motion.presence == 0) hidden++;
    }
    expect(hidden, 1);
    await tester.pumpAndSettle();
    expect(motion.presence, 1);
  }

  group('the lines', () {
    testApp('fill the view from the current one before the rest is laid out', (
      tester,
      app,
    ) async {
      final motion = await open(tester, app, at: 50);
      final shown = motion.lines.where((line) => !line.empty).toList();
      expect(shown.length, lessThan(motion.lines.length));
      expect(shown.first.y, lessThanOrEqualTo(0));
      expect(
        shown.last.y + shown.last.height,
        greaterThanOrEqualTo(_view.height),
      );
      expectInOrder(shown);
    });

    testApp('stay where they are as the rest is laid out', (tester, app) async {
      final motion = await open(tester, app, at: 50);
      final shown = motion.lines.where((line) => !line.empty).toList();
      final places = [for (final line in shown) line.y];
      await tester.pumpAndSettle();
      expect(motion.lines.where((line) => line.empty), isEmpty);
      expect([for (final line in shown) line.y], places);
      expectInOrder(motion.lines);
    });

    testApp('are all there for a hand that takes them at once', (
      tester,
      app,
    ) async {
      final motion = await open(tester, app, at: 50)
        ..grab()
        ..dragBy(-1000);
      expect(motion.lines.where((line) => line.empty), isEmpty);
      expectInOrder(motion.lines);
    });
  });

  group('a seek', () {
    testApp('fades over a long way', (tester, app) async {
      final motion = await open(tester, app);
      await app.player.seek(const Duration(seconds: 80));
      await expectOneLeap(tester, motion);
      expect(motion.lines[80].y, closeTo(_anchor, 0.1));
      expectInOrder(motion.lines);
    });

    testApp('fills the view at once with reduced motion', (tester, app) async {
      final motion = await open(tester, app, at: 30)
        ..calm = true;
      final last = motion.lines.lastIndexWhere((line) => !line.empty);
      await app.player.seek(Duration(seconds: last));
      await tester.pumpFrames120(2);
      expect(motion.lines[last].y, closeTo(_anchor, 0.1));
      final end = motion.lines.lastWhere((line) => !line.empty);
      expect(end.y + end.height, greaterThanOrEqualTo(_view.height));
    });

    testApp('by a key held down keeps the lines in sight', (tester, app) async {
      final motion = await open(tester, app);
      for (var i = 1; i < 20; i++) {
        unawaited(app.player.seek(Duration(seconds: i * 5)));
        await tester.pump(const Duration(milliseconds: 33));
        expect(motion.presence, 1);
      }
    });

    testApp('out of view shows in place once back in view', (
      tester,
      app,
    ) async {
      final motion = await open(tester, app);
      app.inView.value = false;
      await tester.pump();
      await app.player.seek(const Duration(seconds: 80));
      await tester.pump(const Duration(seconds: 1));
      app.inView.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(motion.presence, 1);
      expect(motion.lines[80].y, closeTo(_anchor, 0.1));
    });
  });

  group('a hand', () {
    /// How far the first line follows a drag by [by].
    double drag(LyricsMotion motion, double by) {
      final before = motion.lines.first.y;
      motion.dragBy(by);
      return motion.lines.first.y - before;
    }

    testApp('moves the lines with it, and ever less past their end', (
      tester,
      app,
    ) async {
      final motion = await open(tester, app)
        ..grab();
      expect(drag(motion, 20), 20);
      drag(motion, _middle);
      expect(drag(motion, 20), inExclusiveRange(0, 19));
      expect(drag(motion, 200), lessThan(200 * 0.55));
    });

    testApp('lets lines pulled past their end spring back', (
      tester,
      app,
    ) async {
      final motion = await open(tester, app)
        ..grab()
        ..dragBy(_view.height);
      expect(motion.lines.first.y, greaterThan(_middle + 20));
      motion.letGo(0);
      await tester.pumpAndSettle();
      expect(motion.lines.first.y, closeTo(_middle, 0.5));
      expect(motion.following.value, isFalse);
    });

    testApp('flings lines a little past their end', (tester, app) async {
      final motion = await open(tester, app)
        ..grab()
        ..letGo(3000);
      var furthest = 0.0;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final y = motion.lines.first.y;
        if (y > furthest) furthest = y;
      }
      expect(furthest, inExclusiveRange(_middle + 10, _view.height * 0.75));
      expect(motion.lines.first.y, closeTo(_middle, 0.5));
    });

    testApp('has the lines follow it wherever it catches them past their end', (
      tester,
      app,
    ) async {
      final motion = await open(tester, app)
        ..grab()
        ..letGo(8000);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        motion.touch();
        expect(drag(motion, -10), inInclusiveRange(-10.01, -1));
        motion.letGo(8000);
      }
    });

    testApp('that leaves the last line where the song has it lets them follow '
        'the song again', (tester, app) async {
      final motion = await open(tester, app, at: 99)
        ..grab()
        ..dragBy(-150);
      expect(motion.following.value, isFalse);
      motion.letGo(-200);
      await tester.pumpAndSettle();
      expect(motion.following.value, isTrue);
      expect(motion.lines.last.y, closeTo(_anchor, 0.5));
    });
  });

  testApp('fades over a long way back to the current line', (
    tester,
    app,
  ) async {
    final motion = await open(tester, app);
    final rest = motion.lines.first.y;
    motion
      ..grab()
      ..dragBy(-3000);
    await tester.pumpAndSettle();
    motion.follow();
    await expectOneLeap(tester, motion);
    expect(motion.lines.first.y, closeTo(rest, 0.1));
  });
}

/// Runs a [LyricsMotion] as its view does.
class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with SingleTickerProviderStateMixin {
  LyricsMotion? _motion;

  LyricsMotion open() => _motion =
      LyricsMotion(
        this,
        lyrics: Lyrics.parse(
          [
            for (var i = 0; i < 100; i++)
              '[0${i ~/ 60}:${'${i % 60}'.padLeft(2, '0')}.00]$i',
          ].join('\n'),
        )!,
        player: context.read(),
        locale: null,
      )..layOut(
        _view,
        style: const TextStyle(fontSize: 24),
        scaler: TextScaler.noScaling,
        direction: TextDirection.ltr,
        pixelRatio: 1,
      );

  @override
  void dispose() {
    _motion?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}
