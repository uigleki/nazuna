import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/ui/player/full_player.dart';

import '../../support/app_tester.dart';
import '../../support/songs.dart';

void main() {
  testApp('a speed chosen from the menu shows until it is normal again', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: [song('One')]);
    await app.openPlayer();
    await app.tap(find.byTooltip('More'));
    await app.tap(find.text('Playback speed'));
    await app.tap(find.text('1.25×'));
    await app.back();
    expect(app.player.speed, 1.25);
    await app.tap(find.text('1.25×'));
    await app.tap(find.text('1×'));
    await app.back();
    expect(app.player.speed, 1);
    expect(find.text('1×'), findsNothing);
  });

  testApp('a running sleep timer shows, and leads to where it is set', (
    tester,
    app,
  ) async {
    await app.showPart(FullSeekBar.new);
    app.player.sleepIn(const Duration(minutes: 25));
    await tester.pumpAndSettle();
    await app.tap(find.text('25 min'));
    await app.tap(find.text('Turn off'));
    expect(app.player.sleepAt, isNull);
    expect(find.text('25 min'), findsNothing);
  });

  testApp('a sleep timer counts the minutes down', (tester, app) async {
    await app.showPart(FullSeekBar.new);
    app.player.sleepIn(const Duration(minutes: 25));
    await tester.pump(const Duration(minutes: 5, seconds: 1));
    await tester.pump();
    expect(find.text('20 min'), findsOneWidget);
    app.player.cancelSleep();
  });
}
