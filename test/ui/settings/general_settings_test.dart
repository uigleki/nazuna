import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/settings/general_settings.dart';

import '../../support/app_tester.dart';

void main() {
  testApp('the language changes at once', (tester, app) async {
    await app.start(phone, songs: []);
    await app.tap(find.byTooltip('Settings'));
    await app.tap(find.text('General'));
    await app.tap(find.text('Language'));
    await app.tap(find.text('日本語'));
    expect(find.text('Language'), findsNothing);
    expect(find.text('言語'), findsOneWidget);
  });

  testApp('a light theme has no use for pure black', (tester, app) async {
    await app.showPart(GeneralSettings.new);
    final pureBlack = find.widgetWithText(
      SwitchListTile,
      'Pure black dark theme',
    );
    expect(tester.getSemantics(pureBlack), isSemantics(isEnabled: true));
    await app.tap(find.text('Theme'));
    await app.tap(find.text('Light'));
    expect(tester.getSemantics(pureBlack), isSemantics(isEnabled: false));
  });

  group('a backup', () {
    List<String> playlists(AppTester app) => [
      for (final playlist in app.collections.playlists) playlist.name,
    ];

    testApp('brings back what it was saved with, which can be undone', (
      tester,
      app,
    ) async {
      await app.showPart(GeneralSettings.new);
      app.collections.createPlaylist('Kept');
      await tester.tap(find.text('Back up'));
      await app.pumpUntil(() => app.platform.saved.isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.text('Saved the backup'), findsOneWidget);

      app.platform.backupToOpen = app.platform.saved.single;
      app.collections.createPlaylist('Later');
      await tester.tap(find.text('Restore a backup'));
      await app.pumpUntil(() => playlists(app).length == 1);
      await tester.pumpAndSettle();
      expect(playlists(app), ['Kept']);

      await tester.tap(find.text('Undo'));
      await app.pumpUntil(() => playlists(app).length == 2);
      expect(playlists(app), ['Kept', 'Later']);
    });

    testApp('is told from other files', (tester, app) async {
      await app.showPart(GeneralSettings.new);
      app.platform.backupToOpen = '{}';
      await tester.tap(find.text('Restore a backup'));
      final answer = find.text('This file is not a backup of Nazuna');
      await app.pumpUntil(() => answer.evaluate().isNotEmpty);
    });
  });
}
