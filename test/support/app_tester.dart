import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/artwork.dart';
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
import 'package:nazuna/model/song.dart';
import 'package:nazuna/platform/floating_lyrics.dart';
import 'package:nazuna/platform/home_widget.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/playback/lyrics_controller.dart';
import 'package:nazuna/playback/player.dart';
import 'package:nazuna/ui/drag_handle.dart';
import 'package:nazuna/ui/player/mini_player.dart';
import 'package:nazuna/ui/player/sheet_painter.dart';
import 'package:nazuna/ui/selection.dart';
import 'package:nazuna/ui/shell.dart';
import 'package:nazuna/ui/song_text.dart';
import 'package:nazuna/ui/theme.dart';
import 'package:provider/provider.dart';

import 'data.dart';
import 'fakes.dart';
import 'songs.dart';

const phone = Size(412, 892);
const desktop = Size(1180, 760);

/// A widget test that runs the app, or a part of it, and stops it again even if it fails.
void testApp(
  String description,
  Future<void> Function(WidgetTester tester, AppTester app) body,
) => testWidgets(description, (tester) async {
  final app = AppTester._(tester);
  try {
    await body(tester, app);
  } finally {
    await app._stop();
  }
});

/// The app of one test, with everything it runs on.
class AppTester {
  AppTester._(this._tester);

  final WidgetTester _tester;
  final engine = FakeEngine();
  Dependencies? _parts;
  late final Database database;

  /// The platform of an app on a desktop.
  late final FakePlatform platform;

  /// What the system answers to an app on Android, by method.
  final answers = <String, Object?>{};
  late final FakeChannel android;
  late final _temp = temporaryFolder();

  /// Whether the part shown may move, as it may not behind something else.
  final inView = ValueNotifier(true);

  Dependencies get _running => _parts!;
  Settings get settings => _running.settings;
  Collections get collections => _running.collections;
  Library get library => _running.library;
  PlayerController get player => _running.player;
  PlayStats get stats => _running.stats;
  Covers get covers => _running.covers;
  ArtworkController get artwork => _running.artwork;
  LyricsController get lyrics => _running.lyrics;

  /// Starts the app in a window of [size], with a library of [songs] that have no files, the first of them paused.
  Future<void> start(
    Size size, {
    required List<Song> songs,
    String latest = '0.1.0',
  }) async {
    _make(size, folder: '/music', latest: latest);
    await _tester.runAsync(() async {
      await database.addFiles(songs);
      await library.start();
    });
    await _show();
    await player.playSongs(library.songs);
    await player.pause();
    await _comeToRest();
  }

  /// Starts the app on a phone, with the songs of some [fixtures], for what needs their covers, colors, or lyrics.
  Future<void> startWithFiles(
    List<String> fixtures, {
    Size size = phone,
    bool onAndroid = false,
  }) async {
    // The tests share their covers, but not the time those load in
    forgetCovers();
    final music = Directory('${_temp.path}/music')..createSync();
    for (final (i, name) in fixtures.indexed) {
      File('test/fixtures/$name').copySync('${music.path}/$i $name');
    }
    answers.putIfAbsent(
      'music',
      () => [for (final file in music.listSync()) file.path],
    );
    _make(size, folder: music.path, onAndroid: onAndroid);
    await _tester.runAsync(library.start);
    await _show();
    await player.playSongs(library.songs);
    await player.pause();
    await _comeToRest();
  }

  Future<void> _show() => _tester.pumpWidget(
    MultiProvider(providers: _running.providers, child: const NazunaApp()),
  );

  /// Shows only [part] of the app on a phone.
  /// Unless the app was started before, it has two songs without files, the first of them paused.
  Future<void> showPart(
    Widget Function() part, {
    bool onAndroid = false,
  }) async {
    if (_parts == null) {
      _make(phone, folder: '/music', onAndroid: onAndroid);
      await play([song('a'), song('b')]);
      await player.pause();
    }
    await _tester.pumpWidget(
      MultiProvider(
        providers: [
          ..._running.providers,
          Provider(create: (_) => Picking()),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: appTheme(neutralScheme(Brightness.light)),
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: inView,
              builder: (_, inView, child) =>
                  TickerMode(enabled: inView, child: child!),
              child: Center(child: part()),
            ),
          ),
        ),
      ),
    );
    await _comeToRest();
  }

  /// Plays [songs] that have no files.
  Future<void> play(List<Song> songs) async {
    await _tester.runAsync(() => database.addSongs(songs));
    await player.playSongs(songs);
  }

  /// Makes a window of [size] and everything the app runs on, over the music in [folder], which is not scanned yet.
  void _make(
    Size size, {
    required String folder,
    String latest = '0.1.0',
    bool onAndroid = false,
  }) {
    _tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(_tester.view.reset);
    database = memoryDatabase();
    final settings = Settings();
    final AppPlatform platform;
    if (onAndroid) {
      android = FakeChannel('nazuna/platform', (call) => answers[call.method]);
      platform = AndroidPlatform(settings);
    } else {
      platform = this.platform = FakePlatform(settings, folder);
    }
    final library = Library(database, platform);
    final stats = PlayStats(database);
    _parts = Dependencies(
      settings: settings,
      collections: Collections(database),
      library: library,
      player: PlayerController(
        engine: engine,
        library: library,
        settings: settings,
        stats: stats,
        database: database,
        // The time of the test, and not the real one
        stopwatch: clock.stopwatch,
      ),
      stats: stats,
      covers: Covers(database, _temp.path),
      platform: platform,
      updates: Updates(running: '0.1.0', fetch: () async => latest),
      database: database,
    );
    if (platform is AndroidPlatform) {
      FakeChannel('nazuna/floating_lyrics', (_) => answers['askOverlay']);
      platform
        ..homeWidget = HomeWidget(player)
        ..floatingLyrics = FloatingLyrics(settings, player, lyrics, artwork);
    }
  }

  Future<void> _stop() async {
    if (_parts == null) return;
    await player.pause();
    await _tester.pumpWidget(const SizedBox());
    // A rescan runs in an isolate, in real time
    await pumpUntil(() => !library.scanning);
    player.dispose();
    library.dispose();
    await _tester.pump(const Duration(seconds: 5));
    // Writes begun in the test's own time only go on while it is pumped, and closing the database waits for them.
    var saved = false;
    unawaited(database.settled.then((_) => saved = true));
    await pumpUntil(() => saved);
    // What is still open now would never be closed, as nothing pumps the test anymore, and Windows deletes no open file
    await pumpUntil(() => artwork.idle && covers.idle && lyrics.idle);
  }

  /// Skips to the end of what moves, in steps too long to draw most of it.
  Future<void> _comeToRest() =>
      _tester.pumpAndSettle(const Duration(seconds: 1));

  /// Lets both real time and the test's own time pass until [done], for what runs in isolates or in the engine.
  Future<void> pumpUntil(bool Function() done) async {
    final waited = Stopwatch()..start();
    while (!done()) {
      if (waited.elapsed > const Duration(seconds: 20)) fail('Waited in vain');
      await _tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await _tester.pump();
    }
  }

  /// Keeps the database from saving anything more, as on a full disk.
  Future<void> refuseWrites() => _tester.runAsync(
    () => database.customStatement('PRAGMA query_only = ON'),
  );

  Future<void> lyricsRead() =>
      pumpUntil(() => lyrics.lyrics != null || lyrics.missing);

  Future<void> artworkReady() => pumpUntil(() => artwork.current != null);

  // --- What a user does ----------------------------------------------------

  /// Taps what is in view of [target], and waits for what that moves to come to rest.
  Future<void> tap(Finder target) async {
    await _tester.tap(target.hitTestable());
    await _comeToRest();
  }

  Future<void> longPress(Finder target) async {
    await _tester.longPress(target.hitTestable());
    await _comeToRest();
  }

  /// Opens the tab [name] of a phone, which may be out of view.
  Future<void> openTab(String name) async {
    final tab = find.descendant(
      of: find.byType(TabBar),
      matching: find.text(name),
    );
    await _tester.ensureVisible(tab);
    await _comeToRest();
    await tap(tab);
  }

  /// The song in the mini player, which opens the player.
  Finder get miniPlayer => find
      .descendant(
        of: find.byWidgetPredicate((w) => w is PhoneMini || w is DesktopMini),
        matching: find.byType(SongText),
      )
      .hitTestable();

  /// Where the upper edge of the player is, which covers the window once it is open.
  double get playerTop => _tester
      .getTopLeft(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is SheetPainter,
        ),
      )
      .dy;

  Future<void> openPlayer() => tap(miniPlayer);

  Future<void> closePlayer() => tap(closesPlayer);

  /// Goes back as Android does.
  Future<void> back() async {
    await _tester.binding.handlePopRoute();
    await _comeToRest();
  }
}

/// The button that the player only has while it is open.
final closesPlayer = find.byTooltip('Close player').hitTestable();

/// Empties the memory that covers are shared from.
void forgetCovers() => imageCache
  ..clear()
  ..clearLiveImages();

extension Gestures on WidgetTester {
  /// Draws [count] frames of a 120 Hz screen.
  Future<void> pumpFrames120(int count) async {
    for (var i = 0; i < count; i++) {
      await pump(const Duration(milliseconds: 8));
    }
  }

  /// Drags the handle of the first row by [moves], one after another.
  Future<void> dragHandle(
    List<Offset> moves, {
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    final finger = await startGesture(
      getCenter(find.byType(DragHandle).hitTestable().first),
      kind: kind,
    );
    for (final move in moves) {
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(move / 10);
        await pump(const Duration(milliseconds: 16));
      }
    }
    await pump(const Duration(milliseconds: 300));
    await finger.up();
    await pumpAndSettle();
  }
}
