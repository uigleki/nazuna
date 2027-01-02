import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/settings/lyrics_settings.dart';

import '../../support/app_tester.dart';

void main() {
  Finder setting(String name) => find.widgetWithText(ListTile, name);

  testApp('a desktop has only the size of lyrics to set', (tester, app) async {
    await app.showPart(LyricsSettings.new);
    expect(find.text('Text size'), findsOneWidget);
    expect(setting('Lyrics files'), findsNothing);
  });

  testApp('a folder for lyrics files is kept once chosen', (tester, app) async {
    app.answers['pickLyricsFolder'] = 'tree';
    await app.showPart(LyricsSettings.new, onAndroid: true);
    await app.tap(setting('Lyrics files'));
    expect(app.settings.lyricsTree, 'tree');
  });

  testApp('the folder stays when no other is chosen', (tester, app) async {
    await app.showPart(LyricsSettings.new, onAndroid: true);
    app.settings.lyricsTree = 'tree';
    await app.tap(setting('Lyrics files'));
    expect(app.settings.lyricsTree, 'tree');
  });

  group('the floating lyrics', () {
    final turnOn = setting('Show lyrics over other apps');
    final preview = find.text('This is how the lyrics look');

    testApp('show how they look once they are on', (tester, app) async {
      app.answers['askOverlay'] = true;
      await app.showPart(LyricsSettings.new, onAndroid: true);
      expect(preview, findsNothing);
      await app.tap(turnOn);
      expect(preview, findsWidgets);
    });

    testApp('stay off without the permission', (tester, app) async {
      app.answers['askOverlay'] = false;
      await app.showPart(LyricsSettings.new, onAndroid: true);
      await app.tap(turnOn);
      expect(app.settings.floatingLyrics, isFalse);
      expect(preview, findsNothing);
    });

    testApp('take their own color, and the cover’s again', (tester, app) async {
      await app.showPart(LyricsSettings.new, onAndroid: true);
      app.settings.floatingLyrics = true;
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Custom'));
      await app.tap(find.text('Custom'));
      expect(app.settings.floatingColor, isNotNull);
      await app.tap(find.text('From the cover'));
      expect(app.settings.floatingColor, isNull);
    });
  });
}
