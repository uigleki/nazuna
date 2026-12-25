import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/data/updates.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/playback/player.dart';
import 'package:nazuna/ui/app_scope.dart';
import 'package:nazuna/ui/covers.dart';
import 'package:nazuna/ui/motion.dart';
import 'package:nazuna/ui/shell.dart';

import 'support.dart';

late Directory _temp;

/// Where [app] keeps its data.
late Database database;

/// The app of the running test, from [start] to [stop].
late App app;

/// Empties the memory that covers are shared from.
void forgetCovers() => imageCache
  ..clear()
  ..clearLiveImages();

/// Starts the app with the songs of two [fixtures], and [copies] more of one of them.
Future<SpringValue> start(
  WidgetTester tester,
  Size size, {
  List<String> fixtures = const ['song.flac', 'song.mp3'],
  int copies = 0,
  String latest = '0.1.0',
}) async {
  // The tests share their covers, but not the time those load in
  forgetCovers();
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(() async {
    _temp = Directory.systemTemp.createTempSync('nazuna');
    final music = Directory('${_temp.path}/music')..createSync();
    for (final name in fixtures) {
      File('test/fixtures/$name').copySync('${music.path}/$name');
    }
    for (var i = 0; i < copies; i++) {
      File('test/fixtures/song.mp3').copySync('${music.path}/$i.mp3');
    }
    database = memoryDatabase();
    final settings = Settings();
    final platform = FolderPlatform(settings, music.path);
    final library = Library(database, platform);
    await library.start();
    app = App(
      settings: settings,
      collections: Collections(database),
      library: library,
      player: PlayerController(
        engine: FakeEngine(),
        library: library,
        settings: settings,
        stats: PlayStats(database),
        database: database,
      ),
      covers: Covers(_temp.path),
      platform: platform,
      updates: Updates(running: '0.1.0', fetch: () async => latest),
      database: database,
    );
  });
  await tester.pumpWidget(NazunaApp(app: app));
  await app.player.playSongs(app.library.songs);
  await tester.pump(const Duration(seconds: 1));
  return shellOf(tester).sheet.open;
}

ShellState shellOf(WidgetTester tester) =>
    tester.state<ShellState>(find.byType(Shell));

Future<void> stop(WidgetTester tester) async {
  await app.player.pause();
  await tester.pumpWidget(const SizedBox());
  // A rescan runs in an isolate, in real time
  await pumpUntil(tester, () => !app.library.scanning);
  app.player.dispose();
  app.library.dispose();
  await tester.pump(const Duration(seconds: 5));
  // Writes begun in the test's own time only go on while it is pumped, and closing the database waits for them.
  var saved = false;
  unawaited(database.settled.then((_) => saved = true));
  await pumpUntil(tester, () => saved);
  // Covers still being saved are only closed while the test is pumped
  await delete(_temp, wait: () => _pass(tester));
}

/// Lets both real time and the test's own time pass until [done].
Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
  while (!done()) {
    await _pass(tester);
  }
}

Future<void> _pass(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 10)),
  );
  await tester.pump();
}

Future<void> frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 8));
  }
}

/// Lets every animation end.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> Function(String method, [double? progress, bool button])
backGesture(WidgetTester tester) =>
    (method, [progress, button = false]) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/backgesture',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(
              method,
              progress == null
                  ? null
                  : {
                      'touchOffset': button ? null : [5.0, 400.0],
                      'progress': progress,
                      'swipeEdge': 0,
                    },
            ),
          ),
          (_) {},
        );
