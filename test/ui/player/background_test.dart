import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_tester.dart';

/// Songs whose covers, and so whose colors, differ.
const _twoColors = ['song.flac', 'song.aac'];

void main() {
  /// The pixels of the window, four bytes each.
  Future<Uint8List> picture(WidgetTester tester) async {
    final view = tester.binding.renderViews.single;
    final layer = view.debugLayer! as OffsetLayer;
    final bytes = await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & view.size);
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    });
    return bytes!;
  }

  /// The color of the mini player between its title and its buttons, where only its background shows.
  Future<List<int>> background(WidgetTester tester, AppTester app) async {
    final title = tester.getRect(app.miniPlayer);
    final play = tester.getRect(find.byTooltip('Play').hitTestable());
    final x = play.left.floor() - 2;
    final y = title.bottom.floor();
    final pixels = await picture(tester);
    final at = (y * phone.width.toInt() + x) * 4;
    return pixels.sublist(at, at + 3);
  }

  /// How far two colors are from each other, in the channel where that is most.
  int apart(List<int> a, List<int> b) =>
      [for (var i = 0; i < 3; i++) (a[i] - b[i]).abs()].reduce(math.max);

  Matcher looksLike(List<int> color) => predicate<List<int>>(
    (other) => apart(other, color) < 5,
    'looks like $color',
  );

  Future<void> start(WidgetTester tester, AppTester app) async {
    await app.startWithFiles(_twoColors);
    await app.pumpUntil(
      () =>
          app.artwork.current != null &&
          app.artwork.of(app.player.queue.following?.song) != null,
    );
    await tester.pumpAndSettle();
  }

  /// Starts to drag the mini player to the next song, and leaves it dragged [by].
  Future<TestGesture> drag(
    WidgetTester tester,
    AppTester app, {
    required double by,
  }) async {
    final finger = await tester.startGesture(tester.getCenter(app.miniPlayer));
    await finger.moveBy(const Offset(-kTouchSlop - 1, 0));
    await finger.moveBy(Offset(-by, 0));
    await tester.pump(const Duration(milliseconds: 300));
    return finger;
  }

  testApp('fades to the colors of the next song', (tester, app) async {
    await start(tester, app);
    final first = await background(tester, app);
    await app.player.next();
    await tester.pumpAndSettle();
    expect(await background(tester, app), isNot(looksLike(first)));
  });

  testApp('turns back from halfway through a fade', (tester, app) async {
    await start(tester, app);
    final first = await background(tester, app);
    await app.player.next();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final halfway = await background(tester, app);
    expect(halfway, isNot(looksLike(first)));
    await app.player.back();
    await tester.pump();
    expect(await background(tester, app), looksLike(halfway));
    await tester.pumpAndSettle();
    expect(await background(tester, app), looksLike(first));
  });

  testApp('follows a swipe, and comes back with it', (tester, app) async {
    await start(tester, app);
    final first = await background(tester, app);
    final finger = await drag(tester, app, by: 60);
    expect(apart(await background(tester, app), first), greaterThan(3));
    await finger.moveBy(Offset.zero);
    await finger.up();
    await tester.pumpAndSettle();
    expect(await background(tester, app), looksLike(first));
  });

  testApp('goes on from where a swipe to the next song leaves it', (
    tester,
    app,
  ) async {
    await start(tester, app);
    final first = await background(tester, app);
    final song = app.player.song;
    final finger = await drag(tester, app, by: 200);
    final held = await background(tester, app);
    await finger.up();
    await tester.pump();
    expect(app.player.song, isNot(song));
    expect(await background(tester, app), looksLike(held));
    await tester.pumpAndSettle();
    expect(await background(tester, app), isNot(looksLike(first)));
  });

  testApp('comes back whole from a swipe during a fade begun halfway', (
    tester,
    app,
  ) async {
    await start(tester, app);
    final first = await background(tester, app);
    await app.player.next();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await app.player.back();
    await tester.pump(const Duration(milliseconds: 50));
    final finger = await drag(tester, app, by: 40);
    await finger.moveBy(const Offset(40, 0));
    await finger.up();
    await tester.pumpAndSettle();
    expect(await background(tester, app), looksLike(first));
  });

  testApp('stays out of a swipe with reduced motion', (tester, app) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await start(tester, app);
    final first = await background(tester, app);
    final finger = await drag(tester, app, by: 60);
    expect(await background(tester, app), looksLike(first));
    await finger.cancel();
  });

  group('nothing shows from before the song changed', () {
    /// The window on its way as [turn] shows the player after it was out of view.
    Future<List<Uint8List>> pictures(
      WidgetTester tester,
      Future<void> Function() turn,
    ) async {
      await turn();
      // The first frame only starts the motion, and the next brings what was out of view up to date
      await tester.pumpFrames120(3);
      final pictures = <Uint8List>[];
      for (var i = 0; i < 2; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpFrames120(1);
        pictures.add(await picture(tester));
      }
      await tester.pumpAndSettle();
      return pictures;
    }

    /// How many pixels differ by more than what comes back a frame late, while still too faint to see.
    int differences(Uint8List a, Uint8List b) {
      var count = 0;
      for (var i = 0; i < a.length; i += 4) {
        if (apart(a.sublist(i, i + 3), b.sublist(i, i + 3)) > 12) count++;
      }
      return count;
    }

    /// Changes the song while the player is out of view after [leave], and compares how [turn] brings it back with how it does the next time.
    Future<void> expectFresh(
      WidgetTester tester,
      AppTester app, {
      required Future<void> Function() leave,
      required Future<void> Function() turn,
    }) async {
      await leave();
      final colors = app.artwork.colors;
      await app.player.next();
      await app.pumpUntil(() => !identical(app.artwork.colors, colors));
      await app.lyricsRead();
      await tester.pumpAndSettle();
      final changed = await pictures(tester, turn);
      await leave();
      final again = await pictures(tester, turn);
      for (final (i, picture) in changed.indexed) {
        expect(differences(picture, again[i]), 0, reason: 'picture $i');
      }
    }

    testApp('as the player opens', (tester, app) async {
      await start(tester, app);
      await app.openPlayer();
      await expectFresh(
        tester,
        app,
        leave: app.closePlayer,
        turn: () => tester.tap(app.miniPlayer),
      );
    });

    testApp('as the lyrics turn to the cover', (tester, app) async {
      await start(tester, app);
      await app.openPlayer();
      await expectFresh(
        tester,
        app,
        leave: () async {
          await tester.tapAt(const Offset(200, 300));
          await tester.pumpAndSettle();
        },
        turn: () => tester.tap(app.miniPlayer),
      );
    });
  });
}
