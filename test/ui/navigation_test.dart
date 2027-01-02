import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/settings/settings_page.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

const _tablet = Size(700, 900);

void main() {
  final rail = find.byType(NavigationRail);
  Finder inRail(String section) =>
      find.descendant(of: rail, matching: find.text(section));

  testApp('a window of medium width has a rail instead of tabs', (
    tester,
    app,
  ) async {
    await app.start(_tablet, songs: [song('One')]);
    expect(rail, findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
  });

  testApp('a section of the rail takes the place of the settings', (
    tester,
    app,
  ) async {
    await app.start(_tablet, songs: [song('One', album: 'First')]);
    await app.tap(find.byTooltip('Settings'));
    expect(find.byType(SettingsPage), findsOneWidget);
    await app.tap(inRail('Albums'));
    expect(find.byType(SettingsPage), findsNothing);
    expect(find.text('First'), findsOneWidget);
  });

  testApp('a window keeps its section as it turns', (tester, app) async {
    await app.start(_tablet, songs: [song('One', album: 'First')]);
    await app.tap(inRail('Albums'));
    tester.view.physicalSize = phone;
    await tester.pumpAndSettle();
    expect(rail, findsNothing);
    expect(find.text('First').hitTestable(), findsOneWidget);
  });

  testApp('the sidebar opens a playlist', (tester, app) async {
    await app.start(desktop, songs: [song('One'), song('Two')]);
    app.collections.createPlaylist('Mix', [song('Two')]);
    await tester.pump();
    await app.tap(find.text('Mix'));
    expect(find.text('1 song · 3:00'), findsOneWidget);
  });
}
