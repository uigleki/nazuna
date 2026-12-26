import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/artwork.dart';
import 'package:nazuna/artwork/covers.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/playback/player.dart';
import 'package:nazuna/ui/accent.dart';
import 'package:nazuna/ui/equalizer_bars.dart';
import 'package:nazuna/ui/home.dart';
import 'package:nazuna/ui/list_row.dart';
import 'package:nazuna/ui/player/seek_bar.dart';
import 'package:nazuna/ui/player/sheet_controller.dart';

import '../support.dart';
import '../ui_support.dart';

/// The pixels of the window.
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
          'opening the player',
          const Size(412, 892),
          (sheet) => sheet.collapse(),
          (sheet) => sheet.expand(),
        ),
      ]) {
    testApp('$name shows nothing from before the song changed', (tester) async {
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
        for (var i = 0; i < 2; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await frames(tester, 1);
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
    });
  }

  testApp('the buttons fade to new colors with the background', (tester) async {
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
                  of: find.byIcon(Icons.play_arrow_rounded).hitTestable(),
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
  });

  testApp('a song that is gone leaves the others of its album their cover', (
    tester,
  ) async {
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
      return Covers(database, '${gone.parent.parent.path}/new');
    });
    forgetCovers();
    final artwork = ArtworkController(covers!, player, app.settings);
    await pumpUntil(
      tester,
      () => artwork.of(next)?.large != null && artwork.of(song)?.large != null,
    );
    expect(player.song, song);
    expect(artwork.of(song)!.image, artwork.of(song)!.small);
    expect(artwork.of(next)!.image, isNot(artwork.of(next)!.small));
    await pumpUntil(tester, () => artwork.idle && covers.idle);
    artwork.dispose();
    player.dispose();
    library.dispose();
  });

  testApp('a song changed out of view leaves no fade for later', (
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
  });

  testApp('only the row of what plays takes the colors of its cover', (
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
            of: find.byType(EqualizerBars),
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
  });

  /// The background of the mini player, between its title and its buttons.
  Future<List<int>> background(WidgetTester tester) async {
    final pixels = await picture(tester);
    final at = (832 * 412 + 270) * 4;
    return pixels.sublist(at, at + 3);
  }

  int apart(List<int> a, List<int> b) =>
      [for (var i = 0; i < 3; i++) (a[i] - b[i]).abs()].reduce(math.max);

  testApp('a song changed during the fade carries on from its colors', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await artworkReady(tester);
    await settle(tester);
    final first = await background(tester);
    await app.player.next();
    await pumpUntil(tester, () => app.artwork.of(app.player.song) != null);
    await tester.pump(const Duration(milliseconds: 350));
    final halfway = await background(tester);
    expect(apart(halfway, first), greaterThan(8));
    await app.player.back();
    await tester.pump();
    expect(apart(await background(tester), halfway), lessThan(5));
    await settle(tester);
    expect(apart(await background(tester), first), lessThan(3));
  });

  testApp('the background follows a swipe between songs', (tester) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await nextArtworkReady(tester);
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
    await tester.pump();
    expect(app.player.song, isNot(song));
    expect(apart(await background(tester), held), lessThan(5));
    await settle(tester);
    expect(apart(await background(tester), first), greaterThan(8));
  });

  testApp('a swipe during a fade begun halfway leaves the background whole', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await artworkReady(tester);
    await nextArtworkReady(tester);
    await settle(tester);
    final first = await background(tester);
    await app.player.next();
    await pumpUntil(tester, () => app.artwork.of(app.player.song) != null);
    await tester.pump(const Duration(milliseconds: 200));
    await app.player.back();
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
  });

  testApp('with reduced motion a swipe leaves the background alone', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await nextArtworkReady(tester);
    await settle(tester);
    final first = await background(tester);
    final finger = await grabMini(tester);
    await finger.moveBy(const Offset(-60, 0));
    await tester.pump();
    expect(apart(await background(tester), first), lessThan(3));
    await finger.cancel();
  });

  testApp('controls take the colors of the cover, and nothing else does', (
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
  });

  testApp('buttons stay readable as the theme turns dark', (tester) async {
    await start(tester, const Size(412, 892), fixtures: twoColors);
    await settle(tester);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 32));
      for (final find in [find.byType(TabBar), seekBarPaint]) {
        final colors = Theme.of(tester.element(find.first)).colorScheme;
        final light = colors.primary.computeLuminance() + 0.05;
        final dark = colors.onPrimary.computeLuminance() + 0.05;
        expect(math.max(light / dark, dark / light), greaterThan(4.5));
      }
    }
  });
}
