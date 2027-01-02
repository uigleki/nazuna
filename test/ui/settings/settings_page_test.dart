import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_tester.dart';

void main() {
  final general = find.text('Theme').hitTestable();

  testApp('a phone opens each category on a page of its own', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: []);
    await app.tap(find.byTooltip('Settings'));
    expect(general, findsNothing);
    await app.tap(find.text('General'));
    expect(general, findsOneWidget);
    await app.back();
    expect(find.text('About').hitTestable(), findsOneWidget);
  });

  testApp('a desktop shows the chosen category beside the others', (
    tester,
    app,
  ) async {
    await app.start(desktop, songs: []);
    await app.tap(find.text('Settings'));
    expect(general, findsOneWidget);
    await app.tap(find.text('Window'));
    expect(general, findsNothing);
    expect(find.text('Show a tray icon'), findsOneWidget);
    expect(find.text('About').hitTestable(), findsOneWidget);
  });

  testApp('closing to the tray needs its icon', (tester, app) async {
    await app.start(desktop, songs: []);
    await app.tap(find.text('Settings'));
    await app.tap(find.text('Window'));
    final closes = find.widgetWithText(SwitchListTile, 'Close to the tray');
    expect(tester.getSemantics(closes), isSemantics(isEnabled: true));
    await app.tap(find.text('Show a tray icon'));
    expect(tester.getSemantics(closes), isSemantics(isEnabled: false));
  });

  testApp('tells whether there is a new version', (tester, app) async {
    await app.start(desktop, songs: []);
    await app.tap(find.text('Settings'));
    await app.tap(find.text('About'));
    await app.tap(find.text('Check for updates'));
    expect(find.text('Up to date'), findsOneWidget);
  });
}
