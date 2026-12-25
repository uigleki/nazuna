import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/sections.dart';
import 'package:nazuna/ui/shell.dart';

import 'ui_support.dart';

/// Beside the cover a choice, and under it the song that comes next.
Finder queueControl() => find
    .byWidgetPredicate(
      (w) =>
          w is Tooltip && w.message == 'Queue' ||
          w is Text && w.data == 'Queue',
    )
    .hitTestable()
    .first;

void main() {
  for (final (name, size, text) in const [
    ('phone', Size(412, 892), 1.0),
    ('small phone', Size(320, 568), 1.0),
    ('landscape phone', Size(800, 360), 1.0),
    ('split screen', Size(412, 350), 1.0),
    ('small window', Size(760, 560), 1.0),
    ('desktop', Size(1920, 1080), 1.0),
    ('phone with large text', Size(412, 892), 1.3),
    ('phone with the largest text', Size(412, 892), 2.0),
    ('small phone with large text', Size(360, 640), 1.5),
    ('landscape phone with large text', Size(800, 360), 1.5),
    ('desktop with large text', Size(1180, 760), 1.5),
  ]) {
    testWidgets('fits a $name', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester, size);
      final shell = tester.state<ShellState>(find.byType(Shell));
      for (final (text, section) in const [
        ('Artists', Section.artists),
        ('Albums', Section.albums),
        ('Genres', Section.genres),
        ('Playlists', Section.playlists),
        ('Folders', Section.folders),
      ]) {
        final tab = find.text(text).first;
        await tester.ensureVisible(tab);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(tab);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        final view = find.byWidgetPredicate(
          (w) => w is SectionView && w.section == section,
        );
        expect(view.hitTestable(), findsOneWidget, reason: text);
      }
      shell.sheet.expand();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(queueControl());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await stop(tester);
    });
  }

  testWidgets('large text leaves the controls on a short screen', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, const Size(640, 320));
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    tester.state<ShellState>(find.byType(Shell)).sheet.expand();
    await settle(tester);
    final play = find.byIcon(Icons.pause_rounded).hitTestable();
    final button = find.ancestor(of: play, matching: find.byType(InkWell));
    expect(tester.getRect(button.first).bottom, lessThanOrEqualTo(320 - 24));
    await stop(tester);
  });

  for (final (name, size, guidelines) in [
    (
      'phone',
      const Size(412, 892),
      [androidTapTargetGuideline, labeledTapTargetGuideline],
    ),
    (
      'tablet',
      const Size(700, 900),
      [androidTapTargetGuideline, labeledTapTargetGuideline],
    ),
    // Its targets are dense, for a pointer
    ('desktop', const Size(1180, 760), [labeledTapTargetGuideline]),
  ]) {
    for (final theme in [ThemeChoice.light, ThemeChoice.dark]) {
      testWidgets('is accessible on a $name, ${theme.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        await start(tester, size);
        app.settings.theme = theme;
        // The buttons fade once the theme has
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        final shell = tester.state<ShellState>(find.byType(Shell));
        Future<void> check(String where) async {
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          // What came into view with the last frame
          await tester.pump();
          for (final guideline in [...guidelines, textContrastGuideline]) {
            await expectLater(tester, meetsGuideline(guideline), reason: where);
          }
        }

        for (final text in [
          'Songs', 'Artists', 'Albums', 'Genres', 'Folders', //
        ]) {
          final tab = find.text(text).first;
          await tester.ensureVisible(tab);
          await tester.pump(const Duration(milliseconds: 500));
          await tester.tap(tab);
          await check(text);
        }
        shell.sheet.expand();
        await check('player');
        await tester.tap(queueControl());
        await check('queue');
        shell.sheet.collapse();
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(
          size.width > 1000
              ? find.text('Settings')
              : find.byTooltip('Settings'),
        );
        await check('settings');
        semantics.dispose();
        await stop(tester);
      });
    }
  }
}
