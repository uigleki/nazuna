import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/ui/settings/library_settings.dart';

import '../ui_support.dart';

void main() {
  testApp('the default folder can only be removed next to another', (
    tester,
  ) async {
    await pumpPart(tester, () => const LibrarySettings());
    final remove = find.byIcon(Icons.close_rounded);
    expect(remove, findsNothing);
    final music = (app.platform as DesktopPlatform).defaultFolder;
    app.settings.setFolders([music, '/other']);
    await tester.pump();
    expect(remove, findsNWidgets(2));
    app.settings.setFolders(['/other']);
    await tester.pump();
    expect(remove, findsOneWidget);
    app.settings.setFolders([music]);
    await tester.pump();
    expect(remove, findsNothing);
  });
}
