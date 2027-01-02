import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/player/sleep_sheet.dart';

import '../../support/app_tester.dart';

void main() {
  Future<void> open(WidgetTester tester, AppTester app) async {
    await app.showPart(() => const Text('page'));
    unawaited(showSleepTimer(tester.element(find.text('page'))));
    await tester.pumpAndSettle();
  }

  int? minutesLeft(AppTester app) =>
      app.player.sleepAt?.difference(clock.now()).inMinutes;

  testApp('takes any number of minutes', (tester, app) async {
    await open(tester, app);
    await app.tap(find.text('Custom'));
    await tester.enterText(find.byType(TextField), '25');
    await app.tap(find.text('Start'));
    expect(minutesLeft(app), inInclusiveRange(24, 25));
    expect(find.text('Custom'), findsNothing);
  });

  testApp('takes no timer of zero minutes', (tester, app) async {
    await open(tester, app);
    await app.tap(find.text('Custom'));
    await tester.enterText(find.byType(TextField), '0');
    await app.tap(find.text('Start'));
    expect(app.player.sleepAt, isNull);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testApp('can let the song finish', (tester, app) async {
    await open(tester, app);
    await app.tap(find.byType(Switch));
    expect(app.player.sleepFinishesSong, isTrue);
  });

  testApp('has nothing to finish once it stops after this song', (
    tester,
    app,
  ) async {
    await open(tester, app);
    await app.tap(find.text('End of this song'));
    expect(app.player.stopsAfterCurrent, isTrue);
    unawaited(showSleepTimer(tester.element(find.text('page'))));
    await tester.pumpAndSettle();
    expect(find.text('Stops after this song'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(SwitchListTile)),
      isSemantics(isEnabled: false),
    );
  });
}
