import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  final songs = [song('One')];
  final news = find.text('Version 0.1.1 is available');

  testApp('tells of a new version', (tester, app) async {
    await app.start(phone, songs: songs, latest: '0.1.1');
    await tester.pumpAndSettle();
    expect(news, findsOneWidget);
  });

  testApp('tells of a new version only once the app is in front', (
    tester,
    app,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await app.start(phone, songs: songs, latest: '0.1.1');
    await tester.pumpAndSettle();
    expect(news, findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(news, findsOneWidget);
  });

  testApp('tells of the same version no second time', (tester, app) async {
    await app.start(phone, songs: songs, latest: '0.1.1');
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(news, findsNothing);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(news, findsNothing);
  });

  testApp('the player goes away with the last song of the queue', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: songs);
    await app.openPlayer();
    app.player.removeFromQueue(0);
    await tester.pumpAndSettle();
    expect(find.text('Artists').hitTestable(), findsOneWidget);
  });
}
