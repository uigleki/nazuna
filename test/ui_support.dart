import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/playback/player.dart';
import 'package:nazuna/ui/app_scope.dart';
import 'package:nazuna/ui/covers.dart';
import 'package:nazuna/ui/motion.dart';
import 'package:nazuna/ui/shell.dart';

import 'support.dart';

late Directory _temp;

/// The app of the running test, from [start] to [stop].
late App app;

Future<SpringValue> start(WidgetTester tester, Size size) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(() async {
    _temp = Directory.systemTemp.createTempSync('nazuna');
    final music = Directory('${_temp.path}/music')..createSync();
    for (final name in ['song.flac', 'song.mp3']) {
      File('test/fixtures/$name').copySync('${music.path}/$name');
    }
    final database = memoryDatabase();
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
      database: database,
    );
  });
  await tester.pumpWidget(NazunaApp(app: app));
  await app.player.playSongs(app.library.songs);
  await tester.pump(const Duration(seconds: 1));
  return tester.state<ShellState>(find.byType(Shell)).sheet.open;
}

Future<void> stop(WidgetTester tester) async {
  await app.player.pause();
  await tester.pumpWidget(const SizedBox());
  // A rescan runs in an isolate, in real time
  while (app.library.scanning) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  app.player.dispose();
  app.library.dispose();
  await tester.pump(const Duration(seconds: 5));
  _temp.deleteSync(recursive: true);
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
