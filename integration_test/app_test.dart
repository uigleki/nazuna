import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/covers.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/data/updates.dart';
import 'package:nazuna/dependencies.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/model/equalizer.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/playback/engine.dart';
import 'package:nazuna/playback/player.dart';
import 'package:nazuna/ui/shell.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../test/support/data.dart';
import '../test/support/wav.dart';

/// The app with the real audio engine and the files of its library on disk.
class _App {
  _App(this._tester);

  final WidgetTester _tester;
  late final MpvEngine engine;
  late final Settings settings;
  late final PlayerController player;

  /// Starts with two songs of a minute, First and Second.
  Future<void> start() async {
    final folder = temporaryFolder().path;
    final music = Directory('$folder/music')..createSync();
    for (final name in ['First', 'Second']) {
      File('${music.path}/$name.wav')
          .writeAsBytesSync(silence(const Duration(minutes: 1)));
    }
    final database = Database(
      NativeDatabase.createInBackground(File('$folder/nazuna.sqlite')),
    );
    addTearDown(database.close);
    settings = Settings()..language = 'en';
    final platform = DesktopPlatform(settings, music.path);
    final library = Library(database, platform);
    addTearDown(library.dispose);
    engine = await MpvEngine.create();
    addTearDown(engine.dispose);
    // CI has no sound card
    await engine.player.setAudioDriver('null');
    final stats = PlayStats(database);
    player = PlayerController(
      engine: engine,
      library: library,
      settings: settings,
      stats: stats,
      database: database,
    );
    addTearDown(player.dispose);
    await _tester.pumpWidget(
      MultiProvider(
        providers: Dependencies(
          settings: settings,
          collections: Collections(database),
          library: library,
          player: player,
          stats: stats,
          covers: Covers(database, folder),
          platform: platform,
          updates: Updates(running: '0.1.0', fetch: () async => '0.1.0'),
          database: database,
        ).providers,
        child: const NazunaApp(),
      ),
    );
    addTearDown(() => _tester.pumpWidget(const SizedBox()));
    await library.start();
    await until(
      'the songs show',
      () => find.text('First').evaluate().isNotEmpty,
    );
  }

  Future<void> until(String what, FutureOr<bool> Function() done) async {
    final waited = Stopwatch()..start();
    while (!await done()) {
      if (waited.elapsed > const Duration(seconds: 30)) {
        fail('Timed out: $what');
      }
      await _tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Plays First from the list, until it is heard.
  Future<void> playFirst() async {
    await _tester.tap(find.text('First'));
    await until(
      'the first song is heard',
      () => player.playing && player.position > const Duration(seconds: 1),
    );
  }

  Future<void> tapButton(String tooltip) =>
      _tester.tap(find.byTooltip(tooltip).hitTestable().first);

  /// Whether mpv plays, or would once it has opened the file.
  bool get mpvPlays => engine.player.state.playback.playWhenReady;

  /// Where mpv is, which it reports to the player with a delay.
  Future<Duration?> mpvPosition() async {
    final text = await engine.player.getRawProperty('time-pos');
    return text == null
        ? null
        : Duration(
            microseconds: (double.parse(text) * Duration.microsecondsPerSecond)
                .round(),
          );
  }

  /// mpv answers that it takes a file before it has opened it.
  Future<void> untilOpen(String name) => until('$name opens', () async {
    final path = await engine.player.getRawProperty('path');
    return path != null &&
        path.endsWith('$name.wav') &&
        await mpvPosition() != null;
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  testWidgets('a song plays from the list', (tester) async {
    final app = _App(tester);
    await app.start();
    await app.playFirst();
    expect(app.player.song!.title, 'First');
    expect(app.mpvPlays, isTrue);
  });

  testWidgets('a pause holds mpv where the player shows it', (tester) async {
    final app = _App(tester);
    await app.start();
    await app.playFirst();
    await app.tapButton('Pause');
    // mpv takes a pause before it makes it
    await app.until(
      'mpv pauses',
      () => !app.engine.player.state.playback.playing,
    );
    final paused = await app.mpvPosition();
    await app.until(
      'the pause is reported',
      () => app.engine.player.state.playback.position == paused,
    );
    // Long enough for a song that plays on to be told
    await tester.pump(const Duration(milliseconds: 500));
    expect(await app.mpvPosition(), paused);
  });

  testWidgets('the next song follows by itself', (tester) async {
    final app = _App(tester);
    await app.start();
    await app.playFirst();
    await app.player.seek(const Duration(seconds: 58));
    await app.until(
      'the next song is heard',
      () =>
          app.player.song!.title == 'Second' &&
          app.player.position > const Duration(seconds: 1),
    );
    expect(app.player.playing, isTrue);
    expect(app.player.position, lessThan(const Duration(seconds: 30)));
  });

  group('taps faster than the sound fades', () {
    late _App app;

    Future<void> start(WidgetTester tester) async {
      app = _App(tester);
      await app.start();
      await app.playFirst();
      app.settings.fades = true;
    }

    for (final (taps, plays) in [(2, true), (3, false)]) {
      testWidgets('leave it as the last of $taps wants it', (tester) async {
        await start(tester);
        await Future.wait([for (var i = 0; i < taps; i++) app.player.toggle()]);
        expect(app.player.playing, plays);
        expect(app.mpvPlays, plays);
      });
    }

    testWidgets('pause the next song as well', (tester) async {
      await start(tester);
      await Future.wait([app.player.toggle(), app.player.next()]);
      await app.untilOpen('Second');
      expect(app.mpvPlays, isFalse);
    });
  });

  testWidgets('the input method is only on for a field of text', (
    tester,
  ) async {
    final app = _App(tester);
    await app.start();
    await app.until('shortcuts get the keys', () => !_hasInputMethod());
    await tester.tap(find.byType(TextField).first);
    await app.until('the search gets the input method', _hasInputMethod);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await app.until('shortcuts get the keys again', () => !_hasInputMethod());
  }, skip: !Platform.isWindows);

  for (final rate in [8000, 16000, 32000, 44100, 48000, 96000]) {
    testWidgets('the equalizer keeps a song of $rate Hz as loud as it is', (
      tester,
    ) async {
      final folder = temporaryFolder().path;
      final song = File('$folder/song.wav')
        ..writeAsBytesSync(tone(const Duration(seconds: 2), rate: rate));
      final heard = File('$folder/heard.wav');
      final engine = await MpvEngine.create();
      // Writes what would be heard, faster than it plays
      await engine.player.setRawProperty('ao-pcm-file', heard.path);
      await engine.player.setAudioDriver('pcm');
      await engine.setEqualizer(List.filled(equalizerBands.length, 0.1));
      final ended = engine.ended.first;
      await engine.load(EngineItem(token: 1, path: song.path), play: true);
      await ended.timeout(const Duration(seconds: 30));
      // Closes the file
      await engine.dispose();
      // Past the header, which is longer than that of the plainest files
      final samples = Int16List.sublistView(heard.readAsBytesSync(), 1024);
      final loudest = samples.map((s) => s.abs()).reduce(math.max);
      expect(loudest, inInclusiveRange(2500, 4500));
    });
  }
}

/// Whether Windows has an input method for the view of the app.
bool _hasInputMethod() {
  final user32 = DynamicLibrary.open('user32.dll');
  final imm32 = DynamicLibrary.open('imm32.dll');
  final find = user32
      .lookupFunction<
        IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>),
        int Function(int, int, Pointer<Utf16>, Pointer<Utf16>)
      >('FindWindowExW');
  final getContext = imm32
      .lookupFunction<IntPtr Function(IntPtr), int Function(int)>(
        'ImmGetContext',
      );
  final release = imm32
      .lookupFunction<Int32 Function(IntPtr, IntPtr), int Function(int, int)>(
        'ImmReleaseContext',
      );
  return using((arena) {
    final window = find(
      0,
      0,
      'NAZUNA_WINDOW'.toNativeUtf16(allocator: arena),
      nullptr,
    );
    final view = find(window, 0, nullptr, nullptr);
    expect(view, isNot(0));
    final context = getContext(view);
    if (context != 0) release(view, context);
    return context != 0;
  });
}
