import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/analysis.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/library/scanner.dart';
import 'package:nazuna/library/search.dart';
import 'package:nazuna/library/sort.dart';
import 'package:nazuna/model/loudness.dart';
import 'package:nazuna/model/song.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/playback/engine.dart';

class FolderSource implements MusicSource {
  FolderSource(this.root);
  final String root;

  @override
  Future<ScanRequest> request(Map<String, Song> known) async =>
      ScanRequest(roots: [root], known: known);

  @override
  Stream<void> get changes => const Stream.empty();
}

class FolderPlatform extends DesktopPlatform {
  FolderPlatform(super.settings, super.defaultFolder);

  List<TrayItem> tray = const [];
  bool? inputMethod;

  /// Answers where to save a playlist, once a test completes it.
  final savePlace = Completer<bool>();

  /// Names the files, as a folder would be watched for changes in real time.
  @override
  Future<ScanRequest> request(Map<String, Song> known) async => ScanRequest(
    files: [for (final file in Directory(defaultFolder).listSync()) file.path]
      ..sort(),
    known: known,
  );

  @override
  Future<bool> savePlaylist(String title, String name, String text) =>
      savePlace.future;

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

/// A database of its own for the test.
Database memoryDatabase() {
  final database = Database(NativeDatabase.memory());
  addTearDown(database.close);
  return database;
}

/// The library of the music in [folder], once it is scanned.
Future<Library> scanned(Database database, String folder) async {
  final library = Library(database, FolderSource(folder));
  addTearDown(library.dispose);
  await library.start();
  return library;
}

extension AddSongs on Database {
  /// Adds [songs] as if their files were gone.
  Future<void> addSongs(List<Song> songs) => batch(
    (batch) => batch.insertAll(this.songs, [
      for (final s in songs)
        SongRow(
          id: s.id,
          audioId: s.audioId,
          durationMs: s.duration.inMilliseconds,
          addedAt: DateTime.utc(2026),
        ),
    ]),
  );
}

Listen listen(
  Song song, {
  int seconds = 180,
  PlayEnding ending = PlayEnding.stopped,
}) => Listen(song)
  ..time = Duration(seconds: seconds)
  ..ending = ending;

final _ids = <String>[];

Song song(
  String name, {
  String artist = '',
  String? path,
  Duration duration = const Duration(minutes: 3),
}) => Song(
  id: (_ids.contains(name) ? _ids : (_ids..add(name))).indexOf(name) + 1,
  audioId: name,
  path: path ?? '/music/$name.flac',
  size: 0,
  modified: DateTime.utc(2026),
  title: name,
  artist: artist,
  artists: [if (artist.isNotEmpty) artist],
  album: '',
  albumArtist: '',
  genres: const [],
  languages: const [],
  track: 0,
  disc: 0,
  date: '',
  duration: duration,
  loudness: const Loudness(),
  cover: null,
  search: searchKey([name, artist]),
  sortKey: sortKeyOf(name),
  added: 0,
);

/// Mono PCM at [Analysis.rate]: each part lasts its seconds, as a chord at its peak level, or silence at zero.
Int16List pcm(List<(num, double)> parts) {
  final out = <int>[];
  for (final (seconds, level) in parts) {
    final n = (seconds * Analysis.rate).round();
    for (var i = 0; i < n; i++) {
      final t = i / Analysis.rate;
      final wave =
          (math.sin(2 * math.pi * 220 * t) +
              math.sin(2 * math.pi * 2500 * t) +
              math.sin(2 * math.pi * 9000 * t)) /
          3;
      out.add((wave * level * 32767).round());
    }
  }
  return Int16List.fromList(out);
}

/// A temporary folder of its own for the test, deleted after everything that was set up in it later.
Directory temporaryFolder() {
  final folder = Directory.systemTemp.createTempSync('nazuna');
  addTearDown(() => _delete(folder));
  return folder;
}

/// Deletes [directory], which Windows refuses until every file in it is closed.
Future<void> _delete(Directory directory) async {
  final clock = Stopwatch()..start();
  while (true) {
    try {
      return directory.deleteSync(recursive: true);
    } on FileSystemException {
      if (clock.elapsed > const Duration(seconds: 10)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
}

extension FindByPath on Library {
  Song? byPath(String path) => songs.where((s) => s.path == path).firstOrNull;
}

/// Waits for [done] to hold, which work in other isolates may take a while to make true.
Future<void> until(bool Function() done) async {
  for (var i = 0; i < 1000 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue);
}
