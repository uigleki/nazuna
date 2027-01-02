import 'package:flutter_test/flutter_test.dart';

import '../../support/app_tester.dart';

void main() {
  /// Whether the system was last told to keep the screen on.
  bool keptOn(AppTester app) =>
      (app.android.last('keepScreenOn') as Map?)?['on'] == true;

  /// Opens the player at the lyrics, with the setting turned on.
  Future<void> openLyrics(WidgetTester tester, AppTester app) async {
    await app.startWithFiles(['song.flac'], onAndroid: true);
    await app.lyricsRead();
    app.settings.keepScreenOn = true;
    await app.openPlayer();
    // The cover turns to the lyrics
    await tester.tapAt(const Offset(206, 300));
    await tester.pumpAndSettle();
    await app.player.play();
    await tester.pump(const Duration(seconds: 1));
  }

  testApp('the screen stays on while lyrics show and music plays', (
    tester,
    app,
  ) async {
    await openLyrics(tester, app);
    expect(keptOn(app), isTrue);
  });

  testApp('the screen may turn off once the music stops', (tester, app) async {
    await openLyrics(tester, app);
    await app.player.pause();
    await tester.pumpAndSettle();
    expect(keptOn(app), isFalse);
  });

  testApp('the screen may turn off once the player is closed', (
    tester,
    app,
  ) async {
    await openLyrics(tester, app);
    await tester.tap(closesPlayer);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(keptOn(app), isFalse);
  });
}
