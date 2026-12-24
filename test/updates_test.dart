import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/updates.dart';
import 'package:nazuna/ui/shell.dart';

import 'ui_support.dart';

void main() {
  for (final (latest, running, state) in [
    ('0.1.1', '0.1.0', UpdateState.available),
    ('0.10.0', '0.9.9', UpdateState.available),
    ('1.0.0', '0.9.9', UpdateState.available),
    ('0.1.0', '0.1.0', UpdateState.current),
    ('0.1.0', '0.2.0', UpdateState.current),
    ('nightly', '0.1.0', UpdateState.failed),
  ]) {
    test('$latest over $running is ${state.name}', () async {
      final updates = Updates(running: running, fetch: () async => latest);
      await updates.check();
      expect(updates.state, state);
    });
  }

  test('being offline fails, and can be tried again', () async {
    var online = false;
    final updates = Updates(
      running: '0.1.0',
      fetch: () async =>
          online ? '0.1.1' : throw const SocketException('offline'),
    );
    await updates.check();
    expect(updates.state, UpdateState.failed);
    online = true;
    await updates.check();
    expect(updates.state, UpdateState.available);
  });

  testWidgets('tells of a new version once', (tester) async {
    await start(tester, const Size(412, 892), latest: '0.1.1');
    await settle(tester);
    expect(find.text('Version 0.1.1 is available'), findsOneWidget);
    await tester.drag(
      find.text('Version 0.1.1 is available'),
      const Offset(400, 0),
    );
    await settle(tester);
    expect(find.text('Version 0.1.1 is available'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(NazunaApp(app: app));
    await settle(tester);
    expect(find.text('Version 0.1.1 is available'), findsNothing);
    await stop(tester);
  });
}
