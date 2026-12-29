import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/shell.dart';
import 'package:nazuna/ui/unreadable_data.dart';
import 'package:provider/provider.dart';

import '../support.dart';
import '../ui_support.dart';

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

  testWidgets('starts over once, or again if that failed', (tester) async {
    final started = <Completer<void>>[];
    var restarts = 0;
    await show(
      tester,
      setAside: () {
        started.add(Completer());
        return started.last.future;
      },
      restart: () async => restarts++,
    );
    final button = find.text('Start over');
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button);
    expect(started, hasLength(1));

    started.first.completeError(const FileSystemException('in use'));
    await tester.pump();
    await tester.pump();
    expect(find.text('in use'), findsOneWidget);
    expect(restarts, 0);
    await tester.tap(button);
    expect(started, hasLength(2));
    started.last.complete();
    await tester.pump();
    expect(restarts, 1);
  });

  testApp('the app takes its place', (tester) async {
    await show(tester);
    await tester.tap(find.text('Start over'));
    await tester.pump();
    await start(tester, const Size(1180, 760));
    expect(find.byType(UnreadableData), findsNothing);
    expect((app.platform as FolderPlatform).inputMethod, isFalse);
  });
}
