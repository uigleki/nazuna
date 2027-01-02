import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/tokens.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  final songs = [
    song('One', artist: 'Ann', album: 'First', genres: ['Pop']),
    song('Two', artist: 'Bob', album: 'Second', genres: ['Jazz']),
  ];

  /// Goes to one page after another, each of which [look] gets to see.
  Future<void> visitEveryPage(
    WidgetTester tester,
    AppTester app,
    Future<void> Function(String page) look,
  ) async {
    Future<void> open(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    for (final section in [
      'Songs', 'Artists', 'Albums', 'Genres', 'Playlists', 'Folders', //
    ]) {
      await open(find.text(section).first);
      await look(section);
    }

    await app.openPlayer();
    await look('player');
    // Beside the cover a choice, and under it the song that comes next
    await open(
      find
          .byWidgetPredicate(
            (w) =>
                w is Tooltip && w.message == 'Queue' ||
                w is Text && w.data == 'Queue',
          )
          .hitTestable()
          .first,
    );
    await look('queue');
    await app.closePlayer();

    await open(
      find
          .byWidgetPredicate(
            (w) =>
                w is Tooltip && w.message == 'Settings' ||
                w is Text && w.data == 'Settings',
          )
          .hitTestable()
          .first,
    );
    for (final category in [
      'General', 'Home', 'Library', 'Playback', //
      'Lyrics', 'Window', 'Keyboard shortcuts', 'About',
    ]) {
      await open(find.widgetWithText(ListTile, category));
      await look('settings: $category');
      // A desktop shows it beside the others
      if (!isDesktopSize(tester.view.physicalSize)) await app.back();
    }
  }

  void scaleText(WidgetTester tester, double scale) {
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  for (final (name, size, scale) in const [
    ('small phone', Size(320, 568), 1.0),
    ('split screen', Size(412, 350), 1.0),
    ('small window', Size(760, 560), 1.0),
    ('phone with the largest text', phone, 2.0),
    ('landscape phone with large text', Size(800, 360), 1.5),
    ('desktop with large text', desktop, 1.5),
  ]) {
    testApp('fits a $name', (tester, app) async {
      scaleText(tester, scale);
      await app.start(size, songs: songs);
      // What overflows fails the test by itself
      await visitEveryPage(tester, app, (_) async {});
    });
  }

  testApp('large text leaves the controls on a short screen', (
    tester,
    app,
  ) async {
    scaleText(tester, 1.5);
    const size = Size(640, 320);
    const bar = 24.0;
    await app.start(size, songs: songs);
    tester.view.viewPadding = const FakeViewPadding(top: bar, bottom: bar);
    await tester.pumpAndSettle();
    await app.openPlayer();
    expect(
      tester.getRect(find.byTooltip('Play').hitTestable()).bottom,
      lessThanOrEqualTo(size.height - bar),
    );
  });

  for (final (name, size, theme) in const [
    ('phone', phone, ThemeChoice.light),
    ('phone', phone, ThemeChoice.dark),
    ('desktop', desktop, ThemeChoice.dark),
  ]) {
    final guidelines = [
      // The targets of a desktop are dense, for a pointer
      if (size == phone) androidTapTargetGuideline,
      labeledTapTargetGuideline,
      textContrastGuideline,
    ];
    testApp('is accessible on a $name, ${theme.name}', (tester, app) async {
      await app.start(size, songs: songs);
      app.settings.theme = theme;
      await tester.pumpAndSettle();
      await visitEveryPage(tester, app, (page) async {
        for (final guideline in guidelines) {
          await expectLater(tester, meetsGuideline(guideline), reason: page);
        }
      });
    });
  }
}
