import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/library/scanner.dart';
import 'package:nazuna/model/song.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/playback/engine.dart';

/// Scans every file under [root].
class FolderSource implements MusicSource {
  FolderSource(this.root);
  final String root;

  @override
  Future<ScanRequest> request(Map<String, Song> known) async =>
      ScanRequest(roots: [root], known: known);

  @override
  Stream<void> get changes => const Stream.empty();
}

/// A desktop whose dialogs answer at once, and whose tray and input method only keep what they are told.
class FakePlatform extends DesktopPlatform {
  FakePlatform(super.settings, super.defaultFolder);

  List<TrayItem> tray = const [];
  bool? inputMethod;

  /// What the user picks where a file is asked for.
  PlaylistFile? playlistToOpen;
  String? backupToOpen;

  /// The text of each file saved.
  final saved = <String>[];

  /// Keeps a dialog that asks where to save a file open until it completes.
  Completer<void>? saving;

  /// Names the files, as a folder would be watched for changes in real time.
  @override
  Future<ScanRequest> request(Map<String, Song> known) async {
    final folder = Directory(defaultFolder);
    return folder.existsSync()
        ? ScanRequest(
            files: [for (final file in folder.listSync()) file.path]..sort(),
            known: known,
          )
        // Songs in a folder that is away stay as they are
        : ScanRequest(roots: [defaultFolder], known: known);
  }

  @override
  Future<PlaylistFile?> openPlaylist(String title) async => playlistToOpen;

  @override
  Future<String?> openBackup(String title) async => backupToOpen;

  @override
  Future<bool> savePlaylist(String title, String name, String text) =>
      _save(text);

  @override
  Future<bool> saveBackup(String title, String text) => _save(text);

  Future<bool> _save(String text) async {
    await saving?.future;
    saved.add(text);
    return true;
  }

  @override
  void showTray(List<TrayItem> items) => tray = items;

  @override
  Future<void> setInputMethod({required bool on}) async => inputMethod = on;
}

/// Keeps what it is told, and lets a test end the song.
class FakeEngine implements AudioEngine {
  final _advanced = StreamController<int>.broadcast(sync: true);
  final _ended = StreamController<void>.broadcast(sync: true);
  final _failed = StreamController<EngineFailure>.broadcast(sync: true);
  final _playing = ValueNotifier(false);
  EngineItem? current;
  EngineItem? next;
  Duration loadedAt = Duration.zero;
  double volume = 1;
  final gains = <String, double>{};
  @override
  bool fades = true;
  List<double>? equalizer;
  @override
  Future<void> setEqualizer(List<double>? gains) async => equalizer = gains;

  /// Ends the current song the way the real engine does.
  void finish() {
    final item = next;
    if (item == null) {
      _playing.value = false;
      _ended.add(null);
    } else {
      current = item;
      next = null;
      end = item.end;
      _advanced.add(item.token);
    }
  }

  /// Fails to play the item [token], or else the current one.
  void fail({int? token, bool started = false}) =>
      _failed.add((token: token ?? current!.token, started: started));

  @override
  Stream<int> get advanced => _advanced.stream;
  @override
  Stream<void> get ended => _ended.stream;
  @override
  Stream<EngineFailure> get failed => _failed.stream;
  @override
  ValueListenable<bool> get playing => _playing;
  @override
  Stream<Duration> get positions => const Stream.empty();

  @override
  Future<void> load(EngineItem item, {required bool play}) async {
    current = item;
    next = null;
    loadedAt = item.start;
    end = item.end;
    _playing.value = play;
  }

  @override
  Future<void> setNext(EngineItem? item) async => next = item;

  /// Where the current item ends, as last told.
  Duration? end;
  final seeks = <Duration>[];

  @override
  Future<void> setEnd(int token, Duration? end) async {
    if (token == current?.token) this.end = end;
  }

  @override
  Future<void> setGain(String path, double gain) async => gains[path] = gain;
  @override
  Future<void> play() async => _playing.value = true;
  @override
  Future<void> pause({Duration? fade}) async {
    if (fade != null) await faded?.future;
    _playing.value = false;
  }

  /// Ends a long fade, which is otherwise over at once.
  Completer<void>? faded;

  @override
  Future<void> seek(Duration position) async => seeks.add(position);
  @override
  Future<void> setVolume(double volume) async => this.volume = volume;
  double speed = 1;
  @override
  Future<void> setSpeed(double speed) async => this.speed = speed;
  @override
  final outputs = ValueNotifier<List<AudioOutput>>(const []);
  @override
  Future<void> setOutput(String? name) async {}
  @override
  Future<void> stop() async => _playing.value = false;
  @override
  Future<void> dispose() async {}
}

/// The system's side of the method channel called [name], which gives [answer] to each call.
class FakeChannel {
  FakeChannel(String name, [Object? Function(MethodCall call)? answer])
    : _channel = MethodChannel(name) {
    _messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return answer?.call(call);
    });
    addTearDown(() => _messenger.setMockMethodCallHandler(_channel, null));
  }

  final MethodChannel _channel;
  final _messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  /// What the system was asked to do.
  final calls = <MethodCall>[];

  /// What the latest call of [method] said, or null without one.
  Object? last(String method) =>
      calls.where((call) => call.method == method).lastOrNull?.arguments;

  /// Calls [method] of the app, as the system does.
  Future<void> receive(String method, [Object? arguments]) =>
      _messenger.handlePlatformMessage(
        _channel.name,
        _channel.codec.encodeMethodCall(MethodCall(method, arguments)),
        null,
      );
}
