import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/player/lyrics_view.dart';
import 'package:nazuna/ui/player/queue_view.dart';

import '../../support/app_tester.dart';
import '../../support/songs.dart';

void main() {
  final songs = [song('One'), song('Two')];
  final queue = find.byType(QueueView).hitTestable();
  final noLyrics = find.text('No lyrics').hitTestable();

  group('the player', () {
    testApp('opens from the mini player, and closes again', (
      tester,
      app,
    ) async {
      await app.start(phone, songs: songs);
      await app.openPlayer();
      expect(app.playerTop, 0);
      expect(find.text('Artists').hitTestable(), findsNothing);
      await app.closePlayer();
      expect(find.text('Artists').hitTestable(), findsOneWidget);
    });

    testApp('follows the finger', (tester, app) async {
      await app.start(phone, songs: songs);
      final finger = await tester.startGesture(
        tester.getCenter(app.miniPlayer),
      );
      // Past the distance that tells a drag from a tap
      await finger.moveBy(const Offset(0, -kTouchSlop - 1));
      await tester.pump();
      final before = app.playerTop;
      await finger.moveBy(const Offset(0, -200));
      await tester.pump();
      expect(app.playerTop, closeTo(before - 200, 1));
      await finger.cancel();
    });

    testApp('stays where a finger catches it on its way', (tester, app) async {
      await app.start(phone, songs: songs);
      await tester.tap(app.miniPlayer);
      await tester.pumpFrames120(14);
      final finger = await tester.startGesture(const Offset(200, 600));
      await tester.pump();
      final caught = app.playerTop;
      expect(caught, inExclusiveRange(100, 700));
      await tester.pumpFrames120(10);
      expect(app.playerTop, closeTo(caught, 1));
      await finger.up();
      await tester.pumpAndSettle();
      expect(closesPlayer, findsOneWidget);
    });

    testApp('opens with a flick, and not with a slow nudge', (
      tester,
      app,
    ) async {
      await app.start(phone, songs: songs);
      await tester.fling(app.miniPlayer, const Offset(0, -80), 300);
      await tester.pumpAndSettle();
      expect(closesPlayer, findsNothing);
      await tester.fling(app.miniPlayer, const Offset(0, -80), 1000);
      await tester.pumpAndSettle();
      expect(closesPlayer, findsOneWidget);
    });

    testApp('closes with a flick, and not with a slow nudge', (
      tester,
      app,
    ) async {
      await app.start(phone, songs: songs);
      await app.openPlayer();
      const cover = Offset(200, 300);
      await tester.flingFrom(cover, const Offset(0, 80), 300);
      await tester.pumpAndSettle();
      expect(closesPlayer, findsOneWidget);
      await tester.flingFrom(cover, const Offset(0, 80), 1000);
      await tester.pumpAndSettle();
      expect(closesPlayer, findsNothing);
    });

    testApp('with reduced motion is never seen halfway', (tester, app) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await app.start(phone, songs: songs);
      final tops = {app.playerTop};
      await tester.tap(app.miniPlayer);
      for (var i = 0; i < 40; i++) {
        await tester.pumpFrames120(1);
        tops.add(app.playerTop);
      }
      expect(tops, hasLength(2));
      expect(app.playerTop, 0);
    });

    testApp('leaves drags from the edges of the screen to the system', (
      tester,
      app,
    ) async {
      await app.start(phone, songs: songs);
      tester.view.systemGestureInsets = const FakeViewPadding(
        left: 30,
        right: 30,
        bottom: 32,
      );
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(390, 850), const Offset(-250, 0));
      await tester.dragFrom(const Offset(200, 870), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(app.player.song!.title, 'One');
      expect(closesPlayer, findsNothing);
    });
  });

  testApp('a swipe over the mini player changes the song', (tester, app) async {
    await app.start(phone, songs: songs);
    await tester.drag(app.miniPlayer, const Offset(-250, 0));
    await tester.pumpAndSettle();
    expect(app.player.song!.title, 'Two');
    await tester.drag(app.miniPlayer, const Offset(250, 0));
    await tester.pumpAndSettle();
    expect(app.player.song!.title, 'One');
  });

  group('the pages of a phone', () {
    const cover = Offset(200, 300);

    Future<void> start(AppTester app, {PlayerPage page = .cover}) async {
      await app.start(phone, songs: songs);
      await app.lyricsRead();
      app.settings.playerPage = page;
      await app.openPlayer();
    }

    Future<void> swipe(WidgetTester tester, double by) async {
      await tester.timedDragFrom(
        cover,
        Offset(by, 0),
        const Duration(milliseconds: 200),
      );
      await tester.pumpAndSettle();
    }

    Future<void> flick(WidgetTester tester, double by) =>
        tester.flingFrom(cover, Offset(by, 0), 1500);

    testApp('have the queue on the left, and nothing further', (
      tester,
      app,
    ) async {
      await start(app);
      await swipe(tester, 250);
      expect(queue, findsOneWidget);
      await swipe(tester, 250);
      expect(queue, findsOneWidget);
    });

    testApp('have the lyrics on the right, and leave the song', (
      tester,
      app,
    ) async {
      await start(app);
      await swipe(tester, -250);
      expect(noLyrics, findsOneWidget);
      expect(app.player.song!.title, 'One');
    });

    testApp('open where they were left', (tester, app) async {
      await start(app);
      await swipe(tester, 250);
      await app.closePlayer();
      await app.openPlayer();
      expect(queue, findsOneWidget);
    });

    testApp('turn to the lyrics by a tap on the cover, and back', (
      tester,
      app,
    ) async {
      await start(app);
      await tester.tapAt(cover);
      await tester.pumpAndSettle();
      expect(noLyrics, findsOneWidget);
      await app.tap(app.miniPlayer);
      expect(noLyrics, findsNothing);
      expect(closesPlayer, findsOneWidget);
    });

    testApp('turn to the queue by a tap on the next song', (tester, app) async {
      await start(app);
      await app.tap(find.byTooltip('Queue'));
      expect(queue, findsOneWidget);
    });

    for (final pause in [2, 10, 20]) {
      testApp('turn twice by two flicks $pause frames apart', (
        tester,
        app,
      ) async {
        await start(app, page: PlayerPage.queue);
        await flick(tester, -80);
        await tester.pumpFrames120(pause);
        await flick(tester, -80);
        await tester.pumpAndSettle();
        expect(noLyrics, findsOneWidget);
      });
    }

    testApp('turn back by a flick the other way', (tester, app) async {
      await start(app);
      await flick(tester, -80);
      await tester.pumpFrames120(10);
      await flick(tester, 80);
      await tester.pumpAndSettle();
      expect(noLyrics, findsNothing);
      expect(queue, findsNothing);
    });

    testApp('wait under a finger that catches them', (tester, app) async {
      await start(app);
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpFrames120(12);
      final finger = await tester.startGesture(cover);
      await tester.pump();
      double place() => tester.getTopLeft(find.byType(QueueView)).dx;
      final caught = place();
      expect(caught, inExclusiveRange(-350, -50));
      await tester.pumpFrames120(10);
      expect(place(), closeTo(caught, 1));
      await finger.up();
      await tester.pumpAndSettle();
      expect(queue, findsOneWidget);
    });

    testApp('keep their size as they turn, and so the breaks of their lines', (
      tester,
      app,
    ) async {
      await start(app);
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpFrames120(5);
      final sizes = <Size>{};
      for (var i = 0; i < 60; i++) {
        await tester.pumpFrames120(1);
        sizes.add(tester.getSize(find.byType(QueueView)));
      }
      expect(sizes, hasLength(1));
    });

    testApp('leave a swipe from the edge to the system', (tester, app) async {
      await start(app);
      tester.view.systemGestureInsets = const FakeViewPadding(
        left: 30,
        right: 30,
      );
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(385, 300), const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(noLyrics, findsNothing);
    });

    for (final (what, cut, undo)
        in <
          (
            String,
            Future<void> Function(WidgetTester, AppTester),
            Future<void> Function(WidgetTester, AppTester),
          )
        >[
          (
            'closes the player',
            (_, app) => app.back(),
            (_, app) => app.openPlayer(),
          ),
          (
            'turns the phone',
            (tester, _) async => tester.view.physicalSize = phone.flipped,
            (tester, _) async => tester.view.physicalSize = phone,
          ),
        ]) {
      testApp('are whole again after what $what in the middle of a swipe', (
        tester,
        app,
      ) async {
        await start(app);
        final more = find.byTooltip('More').hitTestable();
        final rest = tester.getCenter(more);
        final finger = await tester.startGesture(const Offset(300, 300));
        for (var i = 0; i < 10; i++) {
          await finger.moveBy(const Offset(-16, 0));
          await tester.pump();
        }
        expect(tester.getCenter(more).dx, lessThan(rest.dx - 80));
        await cut(tester, app);
        await tester.pumpAndSettle();
        await finger.up();
        await undo(tester, app);
        await tester.pumpAndSettle();
        expect(tester.getCenter(more), rest);
      });
    }
  });

  group('the lyrics', () {
    testApp('are those in the file', (tester, app) async {
      await app.startWithFiles(['song.flac'], size: desktop);
      await app.openPlayer();
      await app.lyricsRead();
      await tester.pumpAndSettle();
      expect(find.byType(LyricsView).hitTestable(), findsOneWidget);
    });

    testApp('are missed only once they have been looked for', (
      tester,
      app,
    ) async {
      await app.startWithFiles(['song.flac', 'song.mp3'], size: desktop);
      await app.openPlayer();
      await app.lyricsRead();
      await tester.runAsync(() => File(app.library.songs.last.path).delete());
      await app.player.next();
      await tester.pump();
      expect(noLyrics, findsNothing);
      await app.lyricsRead();
      await tester.pumpAndSettle();
      expect(noLyrics, findsOneWidget);
    });
  });
}
