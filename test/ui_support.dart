import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/colors.dart';
import 'package:nazuna/artwork/covers.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/data/updates.dart';
import 'package:nazuna/dependencies.dart';
import 'package:nazuna/l10n/app_localizations.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/playback/player.dart';
import 'package:nazuna/ui/drag_handle.dart';
import 'package:nazuna/ui/motion.dart';
import 'package:nazuna/ui/shell.dart';
import 'package:nazuna/ui/theme.dart';
import 'package:provider/provider.dart';

import 'support.dart';

late Directory _temp;

/// Where [app] keeps its data.
late Database database;

/// The app of the running test, once it called [start].
Dependencies get app => _app!;
Dependencies? _app;

/// A widget test that may [start] the app, which is stopped again even if the test fails.
void testApp(String description, WidgetTesterCallback body) =>
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        if (_app != null) await _stop(tester);
        _app = null;
      }
    });

/// Empties the memory that covers are shared from.
void forgetCovers() => imageCache
  ..clear()
  ..clearLiveImages();

/// Starts the app with the songs of two [fixtures], and [copies] more of one of them.
/// The first is paused unless it is to be [playing], as the player draws every frame while it plays.
Future<SpringValue> start(
  WidgetTester tester,
  Size size, {
  List<String> fixtures = const ['song.flac', 'song.mp3'],
  int copies = 0,
  String latest = '0.1.0',
  bool playing = false,
}) async {
  // The tests share their covers, but not the time those load in
  forgetCovers();
  _sizeWindow(tester, size);
  // The time of the test, and not the real one
  final stopwatch = clock.stopwatch;
  await tester.runAsync(() async {
    _temp = temporaryFolder();
    final music = Directory('${_temp.path}/music')..createSync();
    for (final name in fixtures) {
      File('test/fixtures/$name').copySync('${music.path}/$name');
    }
    for (var i = 0; i < copies; i++) {
      File('test/fixtures/song.mp3').copySync('${music.path}/$i.mp3');
    }
    _app = _dependencies(music.path, stopwatch, latest: latest);
    await app.library.start();
  });
  await tester.pumpWidget(
    MultiProvider(providers: app.providers, child: const NazunaApp()),
  );
  await app.player.playSongs(app.library.songs);
  if (!playing) await app.player.pause();
  await tester.pump(const Duration(seconds: 1));
  return shellOf(tester).sheet.open;
}

void _sizeWindow(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Shows only [part] of the app on a phone, with two songs that have no files, the first of them paused.
Future<void> pumpPart(WidgetTester tester, Widget Function() part) async {
  _sizeWindow(tester, const Size(412, 892));
  _temp = temporaryFolder();
  _app = _dependencies(_temp.path, clock.stopwatch);
  final songs = [song('a'), song('b')];
  await tester.runAsync(() => database.addSongs(songs));
  await app.player.playSongs(songs);
  await app.player.pause();
  await tester.pumpWidget(
    MultiProvider(
      providers: app.providers,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: appTheme(neutralScheme(Brightness.light)),
        home: Scaffold(body: Center(child: part())),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

/// The app over the music in [folder], which is not scanned yet.
Dependencies _dependencies(
  String folder,
  Stopwatch Function() stopwatch, {
  String latest = '0.1.0',
}) {
  database = memoryDatabase();
  final settings = Settings();
  final platform = FolderPlatform(settings, folder);
  final library = Library(database, platform);
  final stats = PlayStats(database);
  return Dependencies(
    settings: settings,
    collections: Collections(database),
    library: library,
    player: PlayerController(
      engine: FakeEngine(),
      library: library,
      settings: settings,
      stats: stats,
      database: database,
      stopwatch: stopwatch,
    ),
    stats: stats,
    covers: Covers(database, _temp.path),
    platform: platform,
    updates: Updates(running: '0.1.0', fetch: () async => latest),
    database: database,
  );
}

ShellState shellOf(WidgetTester tester) =>
    tester.state<ShellState>(find.byType(Shell));

Future<void> _stop(WidgetTester tester) async {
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
  // What is still open now would never be closed, as nothing pumps the test anymore, and Windows deletes no open file
  await pumpUntil(
    tester,
    () => app.artwork.idle && app.covers.idle && app.lyrics.idle,
  );
}

/// Lets both real time and the test's own time pass until [done].
Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
  final waited = Stopwatch()..start();
  while (!done()) {
    if (waited.elapsed > const Duration(seconds: 20)) fail('Waited in vain');
    await _pass(tester);
  }
}

Future<void> _pass(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 10)),
  );
  await tester.pump();
}

/// The lyrics are read in an isolate, in real time.
Future<void> lyricsRead(WidgetTester tester) =>
    pumpUntil(tester, () => app.lyrics.lyrics != null || app.lyrics.missing);

Future<void> frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 8));
  }
}

/// Lets every animation end, but those that go on while a song plays.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
}

/// Opens the tab [name] of a phone, which may be out of view.
Future<void> openTab(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.text(name));
  await settle(tester);
  await tester.tap(find.text(name).hitTestable());
  await settle(tester);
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

/// Drags the handle of the first row by [moves], one after another.
Future<void> dragHandle(
  WidgetTester tester,
  List<Offset> moves, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  final finger = await tester.startGesture(
    tester.getCenter(find.byType(DragHandle).hitTestable().first),
    kind: kind,
  );
  for (final move in moves) {
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(move / 10);
      await tester.pump(const Duration(milliseconds: 16));
    }
  }
  await tester.pump(const Duration(milliseconds: 300));
  await finger.up();
  await settle(tester);
}
