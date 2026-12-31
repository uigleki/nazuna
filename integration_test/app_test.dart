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

/// A silent mono WAV file.
Uint8List silence(Duration length) =>
    wav(Int16List(8000 * length.inSeconds), rate: 8000);

/// A mono WAV file of a quiet tone.
Uint8List tone(Duration length, {required int rate}) => wav(
  Int16List.fromList([
    for (var i = 0; i < rate * length.inSeconds; i++)
      (3277 * math.sin(2 * math.pi * 440 * i / rate)).round(),
  ]),
  rate: rate,
);

/// A mono WAV file.
Uint8List wav(Int16List samples, {required int rate}) {
  final size = samples.lengthInBytes;
  final out = BytesBuilder();
  void text(String s) => out.add(s.codeUnits);
  void int32(int n) =>
      out.add(Uint8List(4)..buffer.asByteData().setUint32(0, n, Endian.little));
  void int16(int n) =>
      out.add(Uint8List(2)..buffer.asByteData().setUint16(0, n, Endian.little));
  text('RIFF');
  int32(36 + size);
  text('WAVEfmt ');
  int32(16);
  int16(1); // PCM
  int16(1); // channels
  int32(rate);
  int32(rate * 2);
  int16(2);
  int16(16);
  text('data');
  int32(size);
  out.add(Uint8List.sublistView(samples));
  return out.takeBytes();
}

/// Whether Windows has an input method for the view of the app.
bool hasInputMethod() {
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

/// Where mpv is, which it reports to the player with a delay.
Future<Duration> mpvPosition(MpvEngine engine) async {
  final seconds = double.parse(
    (await engine.player.getRawProperty('time-pos'))!,
  );
  return Duration(
    microseconds: (seconds * Duration.microsecondsPerSecond).round(),
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('scans a folder and plays it with the real audio engine', (
    tester,
  ) async {
    Future<void> until(String what, bool Function() done) async {
      final clock = Stopwatch()..start();
      while (!done()) {
        if (clock.elapsed > const Duration(seconds: 30)) {
          fail('Timed out: $what');
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    /// mpv answers that it takes a file before it has opened it, and cannot seek until then.
    Future<void> untilOpen(MpvEngine engine, String name) async {
      final clock = Stopwatch()..start();
      while (true) {
        final path = await engine.player.getRawProperty('path');
        if (path != null &&
            path.endsWith('$name.wav') &&
            await engine.player.getRawProperty('time-pos') != null) {
          return;
        }
        if (clock.elapsed > const Duration(seconds: 30)) {
          fail('Timed out: $name opens');
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    final temp = Directory.systemTemp.createTempSync('nazuna');
    final music = Directory('${temp.path}/music')..createSync();
    for (final name in ['First', 'Second']) {
      File('${music.path}/$name.wav')
          .writeAsBytesSync(silence(const Duration(seconds: 60)));
    }
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final database = Database(
      NativeDatabase.createInBackground(File('${temp.path}/nazuna.sqlite')),
    );
    final settings = Settings()..language = 'en';
    final platform = DesktopPlatform(settings, music.path);
    final library = Library(database, platform);
    final engine = await MpvEngine.create();
    // CI has no sound card
    await engine.player.setAudioDriver('null');
    final stats = PlayStats(database);
    final player = PlayerController(
      engine: engine,
      library: library,
      settings: settings,
      stats: stats,
      database: database,
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: Dependencies(
          settings: settings,
          collections: Collections(database),
          library: library,
          player: player,
          stats: stats,
          covers: Covers(database, temp.path),
          platform: platform,
          updates: Updates(running: '0.1.0', fetch: () async => '0.1.0'),
          database: database,
        ).providers,
        child: const NazunaApp(),
      ),
    );

    if (Platform.isWindows) {
      await until('shortcuts get the keys', () => !hasInputMethod());
      await tester.tap(find.byType(TextField).first);
      await until('the search gets the input method', hasInputMethod);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await until('shortcuts get the keys again', () => !hasInputMethod());
    }

    await library.start();
    final first = find.text('First');
    await until('the songs are listed', () => first.evaluate().isNotEmpty);
    await tester.tap(first);
    await until(
      'the first song plays',
      () => player.song?.title == 'First' && player.playing,
    );
    await until(
      'the position moves',
      () => player.position > const Duration(seconds: 1),
    );

    await tester.tap(find.byTooltip('Pause').hitTestable().first);
    // The player is paused as soon as it is told to, but mpv only a moment later
    await until(
      'it pauses',
      () => !player.playing && !engine.player.state.playback.playing,
    );
    final paused = await mpvPosition(engine);
    await until(
      'the pause is reported',
      () => engine.player.state.playback.position == paused,
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(await mpvPosition(engine), paused);
    expect(engine.player.state.playback.position, paused);

    settings.fades = true;
    await Future.wait([player.toggle(), player.toggle()]);
    expect(engine.player.state.playback.playWhenReady, isFalse);
    await Future.wait([player.toggle(), player.toggle(), player.toggle()]);
    expect(engine.player.state.playback.playWhenReady, isTrue);
    await Future.wait([player.toggle(), player.next()]);
    expect(player.song?.title, 'Second');
    expect(engine.player.state.playback.playWhenReady, isFalse);
    await untilOpen(engine, 'Second');
    await player.back();
    await untilOpen(engine, 'First');
    settings.fades = false;

    await player.seek(const Duration(seconds: 58));
    await until(
      'it seeks',
      () =>
          engine.player.state.playback.position >= const Duration(seconds: 57),
    );
    await tester.tap(find.byTooltip('Play').hitTestable().first);
    await until(
      'the next song plays by itself',
      () => player.song?.title == 'Second' && player.playing,
    );
    await until(
      'its position moves',
      () => player.position > const Duration(seconds: 1),
    );
    expect(player.position, lessThan(const Duration(seconds: 30)));

    await player.pause();
    await player.flush();
    final queue = await database.select(database.queueSongs).get();
    expect(queue, hasLength(2));
  });

  testWidgets('the equalizer keeps songs of every rate as loud as they are', (
    tester,
  ) async {
    final temp = Directory.systemTemp.createTempSync('nazuna');
    for (final rate in [8000, 16000, 32000, 44100, 48000, 96000]) {
      final song = File('${temp.path}/$rate.wav')
        ..writeAsBytesSync(tone(const Duration(seconds: 2), rate: rate));
      final heard = File('${temp.path}/heard-$rate.wav');
      final engine = await MpvEngine.create();
      // Writes what would be heard, faster than it plays
      await engine.player.setRawProperty('ao-pcm-file', heard.path);
      await engine.player.setAudioDriver('pcm');
      await engine.setEqualizer(List.filled(equalizerBands.length, 0.1));
      final ended = engine.ended.first;
      await engine.load(EngineItem(token: 1, path: song.path), play: true);
      await ended.timeout(const Duration(seconds: 30));
      await engine.dispose();
      // Past the header, which is longer than that of the plainest files
      final samples = Int16List.sublistView(heard.readAsBytesSync(), 1024);
      final loudest = samples.map((s) => s.abs()).reduce(math.max);
      expect(loudest, inInclusiveRange(2500, 4500), reason: '$rate Hz');
    }
  });
}
