import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/shell.dart';
import 'package:nazuna/ui/unreadable_data.dart';
import 'package:provider/provider.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  Future<void> show(
    WidgetTester tester, {
    Object error = '',
    bool isNewer = false,
    Future<void> Function()? setAside,
    Future<void> Function()? restart,
  }) => tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => Settings()..language = 'en',
      child: AppFrame(
        home: UnreadableData(
          error: error,
          isNewer: isNewer,
          folder: '/data',
          setAside: setAside ?? () async {},
          restart: restart ?? () async {},
        ),
      ),
    ),
  );

  testWidgets('says why, and where the old data stays', (tester) async {
    await show(
      tester,
      error: SqliteException(
        extendedResultCode: 26,
        message: 'file is not a database',
        causingStatement: 'PRAGMA user_version;',
      ),
    );
    expect(
      find.textContaining('damaged: file is not a database\n'),
      findsOneWidget,
    );
    expect(find.textContaining('stays in /data'), findsOneWidget);
    expect(find.text('Open the download page'), findsNothing);
  });

  testWidgets('data of a later version asks for an update instead', (
    tester,
  ) async {
    await show(tester, isNewer: true);
    expect(find.textContaining('Update Nazuna'), findsOneWidget);
    expect(find.textContaining('damaged'), findsNothing);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, 'Open the download page'),
      findsOneWidget,
    );
  });

  testWidgets('a full disk is no reason to start over', (tester) async {
    var restarts = 0;
    await show(
      tester,
      error: SqliteException(
        extendedResultCode: 13,
        message: 'database or disk is full',
      ),
      restart: () async => restarts++,
    );
    expect(find.textContaining('disk is full'), findsOneWidget);
    expect(find.text('Start over'), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.tap(find.text('Try again'));
    expect(restarts, 1);
  });

  group('starting over', () {
    final button = find.text('Start over');

    testWidgets('sets the data aside once, however often it is asked for', (
      tester,
    ) async {
      final setAside = Completer<void>();
      var times = 0, restarts = 0;
      await show(
        tester,
        setAside: () {
          times++;
          return setAside.future;
        },
        restart: () async => restarts++,
      );
      await tester.tap(button);
      await tester.pump();
      await tester.tap(button);
      setAside.complete();
      await tester.pump();
      expect((times, restarts), (1, 1));
    });

    testWidgets('can be tried again after it failed', (tester) async {
      var free = false, restarts = 0;
      await show(
        tester,
        setAside: () async {
          if (!free) throw const FileSystemException('in use');
        },
        restart: () async => restarts++,
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('in use'), findsOneWidget);
      expect(restarts, 0);
      free = true;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(restarts, 1);
    });
  });

  testApp('the app takes its place, and the keys from it', (tester, app) async {
    await show(tester);
    await app.start(desktop, songs: [song('One')]);
    expect(find.byType(UnreadableData), findsNothing);
    expect(app.platform.inputMethod, isFalse);
  });
}
