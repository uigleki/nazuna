import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/playback/player.dart';
import 'package:nazuna/l10n/app_localizations.dart';
import 'package:nazuna/ui/accent.dart';
import 'package:nazuna/ui/app_scope.dart';
import 'package:nazuna/ui/covers.dart';
import 'package:nazuna/ui/home.dart';
import 'package:nazuna/ui/lyrics_view.dart';
import 'package:nazuna/ui/player_sheet.dart';
import 'package:nazuna/ui/queue_view.dart';
import 'package:nazuna/ui/sleep_sheet.dart';
import 'package:nazuna/ui/song_actions.dart';
import 'package:nazuna/ui/song_list.dart';
import 'package:nazuna/ui/seek_bar.dart';

import 'support.dart';
import 'ui_support.dart';

/// The lyrics are read in an isolate, in real time.
Future<void> lyricsRead(WidgetTester tester) =>
    pumpUntil(tester, () => app.lyrics.lyrics != null || app.lyrics.missing);

/// The pixels of the window.
Future<Uint8List> picture(WidgetTester tester) async {
  final view = tester.binding.renderViews.single;
  final layer = view.debugLayer! as OffsetLayer;
  final bytes = await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & view.size);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

Future<void> artworkReady(WidgetTester tester) =>
    pumpUntil(tester, () => app.artwork.current != null);

Future<void> nextArtworkReady(WidgetTester tester) => pumpUntil(
  tester,
  () => app.artwork.of(app.player.queue.following?.song) != null,
);

/// Begins to swipe the mini player to the next song.
Future<TestGesture> grabMini(WidgetTester tester) async {
  final finger = await tester.startGesture(const Offset(200, 850));
  await finger.moveBy(const Offset(-kTouchSlop - 1, 0));
  return finger;
}

/// What draws the seek bar, within the colors of the cover.
final seekBarPaint = find.descendant(
  of: find.descendant(
    of: find.byType(SeekBar, skipOffstage: false),
    matching: find.byType(Accent, skipOffstage: false),
    skipOffstage: false,
  ),
  matching: find.byType(CustomPaint, skipOffstage: false),
  skipOffstage: false,
);

/// Changes the song, and waits until its colors have reached everything in view.
Future<void> recolored(WidgetTester tester) async {
  final before = app.artwork.colors;
  await app.player.next();
  await app.player.pause();
  await pumpUntil(tester, () => !identical(app.artwork.colors, before));
  await lyricsRead(tester);
  await settle(tester);
}

/// Songs whose covers, and so whose colors, differ.
const twoColors = ['song.flac', 'song.aac'];

void main() {
  for (final (name, size, away, back)
      in <
        (
          String,
          Size,
          void Function(SheetController),
          void Function(SheetController),
        )
      >[
        (
          'from the lyrics to the cover',
          const Size(412, 892),
          (sheet) => sheet.page = PlayerPage.lyrics,
          (sheet) => sheet.page = PlayerPage.cover,
        ),
        (
          'from the queue to the cover',
          const Size(412, 892),
          (sheet) => sheet.page = PlayerPage.queue,
          (sheet) => sheet.page = PlayerPage.cover,
        ),
        (
          'from the cover to the lyrics',
          const Size(412, 892),
          (sheet) => sheet.page = PlayerPage.cover,
          (sheet) => sheet.page = PlayerPage.lyrics,
        ),
        (
          'opening the player',
          const Size(412, 892),
          (sheet) => sheet.collapse(),
          (sheet) => sheet.expand(),
        ),
        (
          'closing the player',
          const Size(412, 892),
          (sheet) => sheet.expand(),
          (sheet) => sheet.collapse(),
        ),
        (
          'opening the player in a wide window',
          const Size(1180, 760),
          (sheet) => sheet.collapse(),
          (sheet) => sheet.expand(),
        ),
      ]) {
    testWidgets('$name shows nothing from before the song changed', (
      tester,
    ) async {
      await start(tester, size, fixtures: twoColors);
      final sheet = shellOf(tester).sheet;
      await artworkReady(tester);
      sheet.expand();
      await settle(tester);

      Future<List<Uint8List>> turn() async {
        final seen = <Uint8List>[];
        back(sheet);
        // The first frame only starts the motion, and the next brings what was out of view up to date
        await frames(tester, 3);
        for (var i = 0; i < 6; i++) {
          await frames(tester, 5);
          seen.add(await picture(tester));
        }
        await settle(tester);
        return seen;
      }

      away(sheet);
      await settle(tester);
      await recolored(tester);
      final changed = await turn();
      away(sheet);
      await settle(tester);
      final again = await turn();
      for (var i = 0; i < changed.length; i++) {
        var different = 0;
        for (var k = 0; k < changed[i].length; k += 4) {
          for (var c = 0; c < 3; c++) {
            // What comes back is a frame late, while still too faint to see
            if ((changed[i][k + c] - again[i][k + c]).abs() > 12) {
              different++;
              break;
            }
          }
        }
        expect(different, 0, reason: 'pixels in picture $i');
      }
      await stop(tester);
    });
  }

  testWidgets('the buttons fade to new colors with the background', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await start(tester, const Size(412, 892), fixtures: twoColors);
    final sheet = shellOf(tester).sheet;
    await artworkReady(tester);
    sheet.expand();
    await settle(tester);
    // The play button, and the favorite button
    List<Color> colors() => [
      tester
          .widget<Material>(
            find
                .ancestor(
                  of: find.byIcon(Icons.pause_rounded).hitTestable(),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color!,
      IconTheme.of(
        tester.element(
          find.byIcon(Icons.favorite_border_rounded).hitTestable(),
        ),
      ).color!,
    ];

    final old = app.artwork.colors;
    expect(colors(), everyElement(old.light.primary));
    await app.player.next();
    await pumpUntil(tester, () => !identical(app.artwork.colors, old));
    final now = app.artwork.colors;
    expect(now.light.primary, isNot(old.light.primary));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(colors().toSet(), hasLength(1), reason: 'in step');
    expect(colors().first, isNot(old.light.primary));
    expect(colors().first, isNot(now.light.primary));
    await tester.pump(const Duration(milliseconds: 360));
    expect(colors(), everyElement(now.light.primary));

    await settle(tester);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    for (var i = 0; i < 100 && colors().first == now.light.primary; i++) {
      await frames(tester, 1);
    }
    expect(colors(), everyElement(now.dark.primary), reason: 'at once');
    await stop(tester);
  });

  testWidgets(
    'a song that is gone leaves the others of its album their cover',
    (tester) async {
      await start(tester, const Size(412, 892), copies: 3);
      final album = [
        for (final song in app.library.songs)
          if (song.hasCover && song.path.endsWith('.mp3')) song,
      ];
      expect({for (final song in album) song.cover}, hasLength(1));
      await artworkReady(tester);
      await settle(tester);
      // Never started, so that no scan takes the song that is gone out of the queue
      final library = Library(database, app.platform);
      final player = PlayerController(
        engine: FakeEngine(),
        library: library,
        settings: app.settings,
        stats: PlayStats(database),
        database: database,
      );
      await player.playSongs(album);
      final song = player.song!;
      final next = player.queue.following!.song;
      expect(next.cover, song.cover);
      final covers = await tester.runAsync(() async {
        final gone = await File(song.path).delete();
        // Where there are no thumbnails yet
        return Covers('${gone.parent.parent.path}/new');
      });
      forgetCovers();
      final artwork = ArtworkController(covers!, player, app.settings);
      await pumpUntil(
        tester,
        () =>
            artwork.of(next)?.large != null && artwork.of(song)?.large != null,
      );
      expect(player.song, song);
      expect(artwork.of(song)!.image, artwork.of(song)!.small);
      expect(artwork.of(next)!.image, isNot(artwork.of(next)!.small));
      artwork.dispose();
      player.dispose();
      library.dispose();
      await stop(tester);
    },
  );

  testWidgets('a song changed out of view leaves no fade for later', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await artworkReady(tester);
    await settle(tester);
    await recolored(tester);
    shellOf(tester).sheet.expand();
    await frames(tester, 3);
    expect(
      Theme.of(tester.element(seekBarPaint.first)).colorScheme.primary,
      app.artwork.colors.light.primary,
    );
    await stop(tester);
  });

  testWidgets('only the row of what plays takes the colors of its cover', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await artworkReady(tester);
    await settle(tester);
    ColorScheme library() =>
        Theme.of(tester.element(find.byType(HomePage))).colorScheme;
    Color row() => tester
        .widget<ListRow>(
          find.ancestor(
            of: find.byType(Equalizer),
            matching: find.byType(ListRow),
          ),
        )
        .color!;
    final gray = library();
    final old = app.artwork.colors;
    expect(row(), old.light.secondaryContainer);
    await app.player.next();
    await pumpUntil(tester, () => !identical(app.artwork.colors, old));
    final now = app.artwork.colors.light.secondaryContainer;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(row(), isNot(now), reason: 'on its way');
    await tester.pump(const Duration(milliseconds: 360));
    expect(row(), now);
    expect(library(), gray);
    await stop(tester);
  });

  testWidgets(
    'the bars wait behind the player, and go on once it looks closed',
    (tester) async {
      await start(tester, const Size(412, 892));
      await artworkReady(tester);
      await settle(tester);
      final sheet = shellOf(tester).sheet;
      final bars = find.descendant(
        of: find.byType(Equalizer, skipOffstage: false),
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
      await stop(tester);
    },
  );

  /// The background of the mini player, between its title and its buttons.
  Future<List<int>> background(WidgetTester tester) async {
    final pixels = await picture(tester);
    final at = (832 * 412 + 270) * 4;
    return pixels.sublist(at, at + 3);
  }

  int apart(List<int> a, List<int> b) =>
      [for (var i = 0; i < 3; i++) (a[i] - b[i]).abs()].reduce(math.max);

  testWidgets('a song changed during the fade carries on from its colors', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await artworkReady(tester);
    await app.player.pause();
    await settle(tester);
    final first = await background(tester);
    await app.player.next();
    await app.player.pause();
    await pumpUntil(tester, () => app.artwork.of(app.player.song) != null);
    await tester.pump(const Duration(milliseconds: 350));
    final halfway = await background(tester);
    expect(apart(halfway, first), greaterThan(8));
    await app.player.back();
    await app.player.pause();
    await tester.pump();
    expect(apart(await background(tester), halfway), lessThan(5));
    await settle(tester);
    expect(apart(await background(tester), first), lessThan(3));
    await stop(tester);
  });

  testWidgets('the background follows a swipe between songs', (tester) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await nextArtworkReady(tester);
    await app.player.pause();
    await settle(tester);
    final first = await background(tester);
    final song = app.player.song;

    Future<TestGesture> drag(double by) async {
      final finger = await grabMini(tester);
      await finger.moveBy(Offset(-by, 0));
      await tester.pump(const Duration(milliseconds: 300));
      return finger;
    }

    var finger = await drag(60);
    expect(apart(await background(tester), first), greaterThan(3));
    await finger.moveBy(Offset.zero);
    await finger.up();
    await settle(tester);
    expect(app.player.song, song);
    expect(apart(await background(tester), first), lessThan(3));

    finger = await drag(200);
    final held = await background(tester);
    await finger.up();
    await app.player.pause();
    await tester.pump();
    expect(app.player.song, isNot(song));
    expect(apart(await background(tester), held), lessThan(5));
    await settle(tester);
    expect(apart(await background(tester), first), greaterThan(8));
    await stop(tester);
  });

  testWidgets(
    'a swipe during a fade begun halfway leaves the background whole',
    (tester) async {
      await start(tester, const Size(412, 892), fixtures: twoColors);
      await artworkReady(tester);
      await nextArtworkReady(tester);
      await app.player.pause();
      await settle(tester);
      final first = await background(tester);
      await app.player.next();
      await app.player.pause();
      await pumpUntil(tester, () => app.artwork.of(app.player.song) != null);
      await tester.pump(const Duration(milliseconds: 200));
      await app.player.back();
      await app.player.pause();
      await tester.pump(const Duration(milliseconds: 50));

      final finger = await grabMini(tester);
      for (var i = 0; i < 4; i++) {
        await finger.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.moveBy(const Offset(40, 0));
      await finger.up();
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(apart(await background(tester), first), lessThan(3));
      await stop(tester);
    },
  );

  testWidgets('with reduced motion a swipe leaves the background alone', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await nextArtworkReady(tester);
    await app.player.pause();
    await settle(tester);
    final first = await background(tester);
    final finger = await grabMini(tester);
    await finger.moveBy(const Offset(-60, 0));
    await tester.pump();
    expect(apart(await background(tester), first), lessThan(3));
    await finger.cancel();
    await stop(tester);
  });

  testWidgets('controls take the colors of the cover, and nothing else does', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await artworkReady(tester);
    await settle(tester);
    ColorScheme tabs() =>
        Theme.of(tester.element(find.byType(TabBar))).colorScheme;
    final page = Theme.of(tester.element(find.byType(HomePage))).colorScheme;
    final old = app.artwork.colors.light.primary;
    expect(tabs().primary, old);
    await app.player.next();
    await pumpUntil(tester, () => app.artwork.colors.light.primary != old);
    final now = app.artwork.colors.light.primary;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tabs().primary, isNot(anyOf(old, now)), reason: 'on its way');
    await settle(tester);
    expect(tabs().primary, now);
    expect(tabs().surface, page.surface);
    expect(tabs().onSurface, page.onSurface);
    expect(tabs().onPrimary, page.onPrimary);
    expect(tabs().onPrimaryContainer, page.onSurface);
    expect(tabs().onSecondaryContainer, page.onSurface);
    await stop(tester);
  });

  testWidgets('buttons stay readable as the theme turns dark', (tester) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await app.player.pause();
    await settle(tester);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 8));
      for (final find in [find.byType(TabBar), seekBarPaint]) {
        final colors = Theme.of(tester.element(find.first)).colorScheme;
        final light = colors.primary.computeLuminance() + 0.05;
        final dark = colors.onPrimary.computeLuminance() + 0.05;
        expect(math.max(light / dark, dark / light), greaterThan(4.5));
      }
    }
    await stop(tester);
  });

  testWidgets('the text of the player is as neutral as that of the app', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await artworkReady(tester);
    shellOf(tester).sheet.expand();
    await settle(tester);
    final player = Theme.of(tester.element(seekBarPaint.first)).colorScheme;
    final page = Theme.of(tester.element(find.byType(HomePage))).colorScheme;
    expect(player.primary, app.artwork.colors.light.primary);
    expect(player.onSurface, page.onSurface);
    expect(player.onSurfaceVariant, page.onSurfaceVariant);
    await stop(tester);
  });

  testWidgets('a menu opened from the player is as white as any other', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await artworkReady(tester);
    shellOf(tester).sheet.expand();
    await settle(tester);
    await tester.tap(find.byType(SongMenuButton).hitTestable().first);
    await settle(tester);
    final sheet = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(sheet.color, Colors.white);
    await tester.tapAt(const Offset(4, 4));
    await settle(tester);
    await stop(tester);
  });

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
    final shell = shellOf(tester);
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

  testWidgets('a phone swipes between the queue, the cover, and the lyrics', (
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
    await stop(tester);
  });

  testWidgets('what turns with the page is laid out only once', (tester) async {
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
    await stop(tester);
  });

  testWidgets('a page swipe cut short leaves no half-turned page', (
    tester,
  ) async {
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
    await stop(tester);
  });

  testWidgets('the cover leads to the lyrics, and the next song to the queue', (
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
    await stop(tester);
  });

  testWidgets('a wide window always has the queue or the lyrics', (
    tester,
  ) async {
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
    await stop(tester);
  });

  testWidgets('a song without lyrics says so, once they have been looked for', (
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
    await stop(tester);
  });

  testWidgets('the volume slider unfolds for the mouse', (tester) async {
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
    await stop(tester);
  });

  testWidgets('a speed other than normal shows on the player', (tester) async {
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
    await stop(tester);
  });

  testWidgets('a running sleep timer shows on the player', (tester) async {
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
    await stop(tester);
  });

  testWidgets('a long press on the progress bar seeks on release', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    shellOf(tester).sheet.expand();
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
      AppScope(
        app: app,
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
    shellOf(tester).sheet.expand();
    await frames(tester, 40);
    expect(open.value, 1);
    expect(open.velocity, 0);
    await stop(tester);
  });
}
