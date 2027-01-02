import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/settings/home_settings.dart';

import '../../support/app_tester.dart';
import '../../support/songs.dart';

void main() {
  testApp('a section left out is gone from the home', (tester, app) async {
    await app.start(phone, songs: [song('One')]);
    await app.openTab('Artists');
    await app.tap(find.byTooltip('Settings'));
    await app.tap(find.text('Home'));
    await app.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Artists'),
        matching: find.byType(Checkbox),
      ),
    );
    await app.back();
    await app.back();
    expect(find.widgetWithText(Tab, 'Artists'), findsNothing);
    expect(find.text('One').hitTestable(), findsWidgets);
  });

  testApp('the handle moves a section', (tester, app) async {
    await app.showPart(HomeSettings.new);
    final [first, second, ...] = app.settings.order;
    await tester.dragHandle(const [Offset(0, 70)]);
    expect(app.settings.order.take(2), [second, first]);
    expect(app.settings.visibleSections, hasLength(Section.values.length));
  });
}
