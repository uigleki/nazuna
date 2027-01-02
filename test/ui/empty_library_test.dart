import 'package:flutter_test/flutter_test.dart';

import '../support/app_tester.dart';

void main() {
  testApp('names the folders where a desktop found no music', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: const []);
    expect(find.textContaining('/music'), findsOneWidget);
    expect(find.text('Add a folder'), findsOneWidget);
  });

  testApp('says that there is no music on Android', (tester, app) async {
    await app.startWithFiles(const [], onAndroid: true);
    expect(find.text('No music yet'), findsOneWidget);
  });

  testApp('asks for the permission to see music', (tester, app) async {
    app.answers['music'] = null;
    await app.startWithFiles(const [], onAndroid: true);
    await app.tap(find.text('Allow access'));
    expect(app.android.calls.last.method, 'askPermission');
  });
}
