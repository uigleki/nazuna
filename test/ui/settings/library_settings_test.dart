import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/settings/library_settings.dart';

import '../../support/app_tester.dart';
import '../../support/songs.dart';

void main() {
  final remove = find.byTooltip('Remove');

  for (final (folders, removable) in const [
    (['/music'], 0),
    (['/other'], 1),
    (['/music', '/other'], 2),
  ]) {
    testApp('$removable of $folders can be removed', (tester, app) async {
      // Without any other, the default one is used again
      await app.showPart(LibrarySettings.new);
      expect(app.platform.defaultFolder, '/music');
      app.settings.setFolders(folders);
      await tester.pump();
      expect(remove, findsNWidgets(removable));
    });
  }

  testApp('a removed folder comes back with undo', (tester, app) async {
    await app.showPart(LibrarySettings.new);
    app.settings.setFolders(['/music', '/other']);
    await tester.pumpAndSettle();
    await app.tap(remove.last);
    expect(app.platform.folders, ['/music']);
    await app.tap(find.text('Undo'));
    expect(app.platform.folders, ['/music', '/other']);
  });

  testApp('the history can be cleared, and comes back with undo', (
    tester,
    app,
  ) async {
    await app.showPart(LibrarySettings.new);
    final played = song('a');
    app.stats.save(listen(played));
    await tester.tap(find.text('Clear play history'));
    final undo = find.text('Undo');
    await app.pumpUntil(() => undo.evaluate().isNotEmpty);
    expect(app.stats.of(played).plays, 0);
    await tester.pumpAndSettle();
    await tester.tap(undo);
    await app.pumpUntil(() => app.stats.of(played).plays == 1);
  });

  group('the shortest song', () {
    final slider = find.byType(Slider);

    testApp('is set once the slider is let go of', (tester, app) async {
      await app.showPart(LibrarySettings.new);
      app.settings.shortest = 0;
      await tester.pump();
      final finger = await tester.startGesture(tester.getCenter(slider));
      await finger.moveBy(const Offset(30, 0));
      await finger.moveBy(const Offset(30, 0));
      await tester.pump();
      expect(app.settings.shortest, 0);
      expect(find.textContaining('Shorter than'), findsOneWidget);
      await finger.up();
      await tester.pumpAndSettle();
      expect(app.settings.shortest, isPositive);
    });

    testApp('is left alone by a finger that scrolls the page', (
      tester,
      app,
    ) async {
      await app.showPart(LibrarySettings.new);
      app.settings.shortest = 0;
      await tester.pump();
      final finger = await tester.startGesture(
        tester.getCenter(slider) + const Offset(80, 0),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await finger.moveBy(const Offset(0, -40));
      await finger.moveBy(const Offset(0, -40));
      await finger.up();
      await tester.pumpAndSettle();
      expect(app.settings.shortest, 0);
    });
  });
}
