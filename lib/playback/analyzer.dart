import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import 'package:path/path.dart' as p;

import '../library/analysis.dart';

/// Writes the audio of the file at the first path to the second, as raw
/// signed 16-bit mono PCM at [Analysis.rate].
typedef Decode = Future<void> Function(String path, String out);

/// Analyzes the songs asked for, one at a time, and keeps the results on
/// disk.
class Analyzer extends ChangeNotifier {
  Analyzer(this._dir, {this._decode = decodeWithMpv});

  final String _dir;
  final Decode _decode;

  /// The latest results by path, with the key of the file they came from.
  /// A null result is a file that could not be analyzed.
  final _done = <String, ({String key, Analysis? result})>{};
  List<String> _wanted = const [];

  /// Paths looked for on disk since they were last analyzed.
  final _looked = <String>{};
  bool _busy = false;
  bool _disposed = false;

  static const _kept = 16;

  /// What is known of [path], or null while it isn't known or couldn't be
  /// analyzed.
  Analysis? of(String path) {
    final done = _done[path];
    if (done != null || !_looked.add(path)) return done?.result;
    // Read at once, small as it is, so that a song analyzed before opens
    // trimmed.
    try {
      final key = _key(path, File(path).statSync());
      final cached = _cacheFile(key);
      if (key == null || !cached.existsSync()) return null;
      final bytes = cached.readAsBytesSync();
      final result = Analysis.decode(bytes);
      if (result != null || _failed(bytes)) _keep(path, key, result);
      return result;
    } on FileSystemException {
      return null;
    }
  }

  void _keep(String path, String key, Analysis? result) {
    _looked.remove(path);
    _done.remove(path);
    _done[path] = (key: key, result: result);
    while (_done.length > _kept) {
      _done.remove(_done.keys.first);
    }
  }

  /// Analyzes [paths] in this order, in place of what was asked before.
  void want(List<String> paths) {
    if (listEquals(paths, _wanted)) return;
    _wanted = paths;
    unawaited(_work());
  }

  Future<void> _work() async {
    if (_busy) return;
    _busy = true;
    try {
      while (!_disposed) {
        final asked = _wanted;
        String? path;
        String? key;
        for (final wanted in asked) {
          final k = await _keyOf(wanted);
          if (_done[wanted]?.key == k) continue;
          path = wanted;
          key = k;
          break;
        }
        if (path == null || key == null) {
          if (identical(asked, _wanted)) return;
          continue;
        }
        _keep(path, key, await _analyze(path, key));
        if (!_disposed) notifyListeners();
      }
    } finally {
      _busy = false;
    }
  }

  /// Keys a file as the scanner does, so a changed file is analyzed again.
  /// Null for a file that isn't there.
  static String? _key(String path, FileStat stat) =>
      stat.type == FileSystemEntityType.notFound
      ? null
      : '$path:${stat.size}:${stat.modified.millisecondsSinceEpoch}';

  static Future<String> _keyOf(String path) async {
    try {
      return _key(path, await File(path).stat()) ?? '$path:missing';
    } on FileSystemException {
      return '$path:missing';
    }
  }

  /// Kept for a file that can't be analyzed, so it isn't tried again. Any
  /// other cache that doesn't decode is from an older version, and analyzed
  /// again.
  static final _failure = Uint8List(1);

  static bool _failed(Uint8List bytes) => bytes.length == _failure.length;

  File _cacheFile(String? key) =>
      File(p.join(_dir, '${sha1.convert(utf8.encode(key ?? ''))}.analysis'));

  Future<Analysis?> _analyze(String path, String key) async {
    if (key.endsWith(':missing')) return null;
    final cached = _cacheFile(key);
    final name = p.basenameWithoutExtension(cached.path);
    try {
      if (await cached.exists()) {
        final bytes = await cached.readAsBytes();
        final result = Analysis.decode(bytes);
        if (result != null || _failed(bytes)) return result;
      }
    } on FileSystemException {
      // Analyzed again below.
    }
    final pcm = p.join(_dir, '$name.pcm');
    Analysis? result;
    try {
      await Directory(_dir).create(recursive: true);
      await _decode(path, pcm);
      result = await _analyzeApart(pcm);
    } on TimeoutException catch (e) {
      // Perhaps only slow this time, so tried again in a later session.
      debugPrint('Could not analyze $path: $e');
      return null;
    } on Object catch (e) {
      debugPrint('Could not analyze $path: $e');
    } finally {
      try {
        await File(pcm).delete();
      } on FileSystemException {
        // Never written.
      }
    }
    try {
      // Written whole or not at all, so a crash doesn't leave one behind.
      final part = File('${cached.path}.part');
      await part.writeAsBytes(result?.encode() ?? _failure, flush: true);
      await part.rename(cached.path);
    } on FileSystemException catch (e) {
      debugPrint('Could not keep the analysis of $path: $e');
    }
    return result;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A closure made in an [Analyzer] method could carry the analyzer along.
Future<Analysis> _analyzeApart(String pcm) =>
    Isolate.run(() => analyzePcm(pcm));

/// Reads the PCM [Decode] wrote.
Analysis analyzePcm(String path) {
  final file = File(path).openSync();
  try {
    final length = file.lengthSync();
    if (length < 2) throw const FormatException('No audio');
    final builder = AnalysisBuilder(length ~/ 2);
    final buffer = Uint8List(1 << 16);
    var carry = 0;
    while (true) {
      final read = file.readIntoSync(buffer, carry);
      if (read == 0) break;
      final filled = carry + read;
      final whole = filled & ~1;
      builder.add(buffer.buffer.asInt16List(0, whole ~/ 2));
      carry = filled - whole;
      if (carry > 0) buffer[0] = buffer[whole];
    }
    return builder.finish();
  } finally {
    file.closeSync();
  }
}

/// Decodes with a player of its own, never heard, which writes what it would
/// play to a file as fast as it decodes.
Future<void> decodeWithMpv(String path, String out) async {
  final player = Player(
    configuration: const PlayerConfiguration(
      autoPlay: false,
      resumePlayback: false,
    ),
  );
  final done = Completer<void>();
  final subscriptions = [
    player.stream.completed.listen((v) {
      if (v && !done.isCompleted) done.complete();
    }),
    player.stream.error.listen((e) {
      if (e is EndFileError && !done.isCompleted) {
        done.completeError(e.message);
      }
    }),
  ];
  try {
    await player.setAudioDriver('pcm');
    await player.setRawProperty('ao-pcm-file', out);
    await player.setRawProperty('ao-pcm-waveheader', 'no');
    await player.setRawProperty('audio-format', 's16');
    await player.setRawProperty('audio-channels', 'mono');
    await player.setRawProperty('audio-samplerate', '${Analysis.rate}');
    await player.open(Media(Uri.file(path).toString()), play: true);
    await done.future.timeout(const Duration(minutes: 5));
  } finally {
    for (final s in subscriptions) {
      await s.cancel();
    }
    // Closes the file, which is only complete then.
    await player.dispose();
  }
}
