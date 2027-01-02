import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/colors.dart';
import 'package:nazuna/ui/equalizer_bars.dart';
import 'package:nazuna/ui/home.dart';
import 'package:nazuna/ui/list_row.dart';
import 'package:nazuna/ui/tint.dart';

import '../support/app_tester.dart';

/// Songs whose covers, and so whose colors, differ.
const _twoColors = ['song.flac', 'song.aac'];

void main() {
  Future<void> start(WidgetTester tester, AppTester app) async {
    await app.startWithFiles(_twoColors);
    await app.artworkReady();
    await tester.pumpAndSettle();
  }

  /// Goes to the next song, and returns its colors once they are there.
  Future<CoverColors> next(AppTester app) async {
    final before = app.artwork.colors;
    await app.player.next();
    await app.pumpUntil(() => !identical(app.artwork.colors, before));
    return app.artwork.colors;
  }

  Future<void> halfAFade(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(Tint.duration ~/ 2);
  }

  ColorScheme schemeOf(WidgetTester tester, Finder finder) =>
      Theme.of(tester.element(finder)).colorScheme;

  /// The colors of the play button and of the heart.
  List<Color> buttons(WidgetTester tester) => [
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
      tester.element(find.byIcon(Icons.favorite_border_rounded).hitTestable()),
    ).color!,
  ];

  testApp('controls take the colors of the cover, and nothing else does', (
    tester,
    app,
  ) async {
    await start(tester, app);
    final page = schemeOf(tester, find.byType(HomePage));
    final tabs = schemeOf(tester, find.byType(TabBar));
    expect(tabs.primary, app.artwork.colors.light.primary);
    expect(page.primary, neutralScheme(Brightness.light).primary);
    for (final (read, name) in <(Color Function(ColorScheme), String)>[
      ((s) => s.surface, 'surface'),
      ((s) => s.onSurface, 'onSurface'),
      ((s) => s.onPrimary, 'onPrimary'),
    ]) {
      expect(read(tabs), read(page), reason: name);
    }
  });

  testApp('controls fade to the colors of the next cover', (tester, app) async {
    await start(tester, app);
    Color tabs() => schemeOf(tester, find.byType(TabBar)).primary;
    final old = tabs();
    final now = (await next(app)).light.primary;
    await halfAFade(tester);
    expect(tabs(), isNot(anyOf(old, now)));
    await tester.pumpAndSettle();
    expect(tabs(), now);
  });

  testApp('the buttons of the player fade in step', (tester, app) async {
    await start(tester, app);
    await app.openPlayer();
    final old = app.artwork.colors.light.primary;
    expect(buttons(tester), everyElement(old));
    final now = (await next(app)).light.primary;
    await halfAFade(tester);
    final [play, heart] = buttons(tester);
    expect(play, heart);
    expect(play, isNot(anyOf(old, now)));
    await tester.pumpAndSettle();
    expect(buttons(tester), everyElement(now));
  });

  testApp('a song changed out of view leaves no fade for later', (
    tester,
    app,
  ) async {
    await start(tester, app);
    final now = await next(app);
    await tester.pumpAndSettle();
    await tester.tap(app.miniPlayer);
    await tester.pumpFrames120(40);
    expect(buttons(tester).first, now.light.primary);
    await tester.pumpAndSettle();
  });

  testApp('only the row of what plays takes the colors of its cover', (
    tester,
    app,
  ) async {
    await start(tester, app);
    Color row() => tester
        .widget<ListRow>(
          find.ancestor(
            of: find.byType(EqualizerBars),
            matching: find.byType(ListRow),
          ),
        )
        .color!;
    expect(row(), app.artwork.colors.light.secondaryContainer);
    final now = (await next(app)).light.secondaryContainer;
    await halfAFade(tester);
    expect(row(), isNot(now));
    await tester.pumpAndSettle();
    expect(row(), now);
  });

  testApp('buttons stay readable as the theme turns dark', (tester, app) async {
    await start(tester, app);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 32));
      final colors = schemeOf(tester, find.byType(TabBar));
      final light = colors.primary.computeLuminance() + 0.05;
      final dark = colors.onPrimary.computeLuminance() + 0.05;
      final contrast = light > dark ? light / dark : dark / light;
      expect(contrast, greaterThan(4.5));
    }
  });
}
