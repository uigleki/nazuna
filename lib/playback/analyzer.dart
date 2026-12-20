import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import 'package:path/path.dart' as p;

import '../data/cache.dart';
import '../library/analysis.dart';
import '../library/song.dart';
import 'engine.dart';

/// Writes the audio of the file at the first path to the second, as raw signed 16-bit mono PCM at [Analysis.rate].
typedef Decode = Future<void> Function(String path, String out);

/// Analyzes the songs asked for, one at a time, and keeps the results on disk.
class Analyzer extends ChangeNotifier {
  Analyzer(this._dir, {this._decode = decodeWithMpv});

  final String _dir;
  final Decode _decode;

  /// Told where the sound of each song analyzed is, and how long its audio is.
  void Function(Song song, Sound sound, Duration length)? onAnalyzed;

  /// Whether [song] still needs what [onAnalyzed] tells, which the cache doesn't hold.
  bool Function(Song song)? needsSound;

  /// Files that gave nothing for their audio, not tried again until they change.
  final _givenUp = <SongVersion>{};

  /// The latest results by the song's audio, or null for one that could not be analyzed.
  final _done = <String, Analysis?>{};
  List<Song> _wanted = const [];

  /// Audio looked for on disk since it was last analyzed.
  final _looked = <String>{};
  bool _busy = false;
  bool _disposed = false;

  static const _kept = 16;

  /// What is known of [song], or null while it isn't known or couldn't be analyzed.
  Analysis? of(Song song) {
    final id = song.audioId;
    if (_done.containsKey(id) || !_looked.add(id)) return _done[id];
    // Read at once, small as it is, so that a song analyzed before opens with its moodbar.
    final cached = _cacheFile(id);
    try {
      if (!cached.existsSync()) return null;
      final bytes = cached.readAsBytesSync();
      final result = Analysis.decode(bytes);
      if (result != null || _failed(bytes)) _keep(id, result);
      unawaited(markUsed(cached));
      return result;
    } on FileSystemException {
      return null;
    }
  }

  void _keep(String id, Analysis? result) {
    _looked.remove(id);
    _done.remove(id);
    _done[id] = result;
    while (_done.length > _kept) {
      _done.remove(_done.keys.first);
    }
  }

  /// Analyzes [songs] in this order, in place of what was asked before.
  void want(List<Song> songs) {
    _wanted = songs;
    unawaited(_work());
  }

  bool _needsSound(Song song) => needsSound?.call(song) ?? false;

  Future<void> _work() async {
    if (_busy) return;
    _busy = true;
    final notReady = <String>{};
    try {
      while (!_disposed) {
        final song = _wanted
            .where(
              (s) =>
                  (!_done.containsKey(s.audioId) || _needsSound(s)) &&
                  !notReady.contains(s.audioId) &&
                  !_givenUp.contains(s.version),
            )
            .firstOrNull;
        if (song == null) return;
        final analyzed = await _analyze(song);
        if (analyzed == null) {
          notReady.add(song.audioId);
          continue;
        }
        _keep(song.audioId, analyzed.result);
        // A file that can't be decoded gives no sound, and the next one would fail the same way
        if (_needsSound(song)) _givenUp.add(song.version);
        if (!_disposed) notifyListeners();
      }
    } finally {
      _busy = false;
    }
  }

  /// Kept for a song that can't be analyzed, so it isn't tried again.
  /// Anything else that doesn't decode was made another way, and is analyzed again.
  static final _failure = Uint8List(1);

  static bool _failed(Uint8List bytes) => bytes.length == _failure.length;

  static const _extension = '.analysis';

  File _cacheFile(String id) => File(p.join(_dir, '$id$_extension'));

  /// Deletes what is left of songs other than [audioIds], and keeps the cache from growing without end.
  Future<void> trim(Set<String> audioIds) => trimCache(
    _dir,
    names: audioIds,
    extension: _extension,
    limit: 100 * 1000 * 1000,
  );

  /// A FLAC file has its audio ID in its header, and so already while it is being copied.
  static bool _isPartial(Song song, Duration length) =>
      p.extension(song.path).toLowerCase() == '.flac' &&
      length < song.duration - const Duration(seconds: 1);

  /// Null while the file is missing or incomplete, to try again when next asked for.
  Future<({Analysis? result})?> _analyze(Song song) async {
    final path = song.path;
    if (!await File(path).exists()) return null;
    final cached = _cacheFile(song.audioId);
    try {
      if (!_needsSound(song) && await cached.exists()) {
        final bytes = await cached.readAsBytes();
        final result = Analysis.decode(bytes);
        if (result != null || _failed(bytes)) return (result: result);
      }
    } on FileSystemException {
      // Analyzed again below
    }
    final pcm = p.join(_dir, '${song.audioId}.pcm');
    Analysis? result;
    try {
      await Directory(_dir).create(recursive: true);
      await _decode(path, pcm);
      final (analysis, sound, length) = await _analyzeApart(pcm);
      if (_isPartial(song, length)) {
        _givenUp.add(song.version);
        return null;
      }
      result = analysis;
      onAnalyzed?.call(song, sound, length);
    } on TimeoutException catch (e) {
      // Perhaps only slow this time, so tried again in a later session.
      debugPrint('Could not analyze $path: $e');
      return (result: null);
    } on Object catch (e) {
      debugPrint('Could not analyze $path: $e');
    } finally {
      try {
        await File(pcm).delete();
      } on FileSystemException {
        // Never written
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
    return (result: result);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A closure made in an [Analyzer] method could carry the analyzer along.
Future<(Analysis, Sound, Duration)> _analyzeApart(String pcm) =>
    Isolate.run(() => analyzePcm(pcm));

/// Reads the PCM [Decode] wrote.
(Analysis, Sound, Duration) analyzePcm(String path) {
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

/// Decodes with a player of its own, never heard, which writes what it would play to a file as fast as it decodes.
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
    await player.open(Media(mediaUri(path)), play: true);
    await done.future.timeout(const Duration(minutes: 5));
  } finally {
    for (final s in subscriptions) {
      await s.cancel();
    }
    // Closes the file, which is only complete then
    await player.dispose();
  }
}
