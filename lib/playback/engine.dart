import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';

import 'equalizer.dart';

/// One file handed to the engine. [token] identifies the queue entry, so the
/// same file can appear twice.
class EngineItem {
  const EngineItem({required this.token, required this.path, this.gain = 1});

  final int token;
  final String path;

  /// Linear ReplayGain factor, already limited so that peaks don't clip.
  final double gain;
}

/// An audio output, by mpv's name for it and the system's description.
typedef AudioOutput = ({String name, String description});

/// Plays one item and, gaplessly, the one queued behind it. The queue itself
/// belongs to the caller.
abstract interface class AudioEngine {
  /// Emits the token of an item that started by following the previous one.
  Stream<int> get advanced;

  /// Emits when the current item finished and nothing was queued behind it.
  Stream<void> get ended;

  /// Emits when the current item could not be played.
  Stream<String> get failed;

  /// Whether the engine intends to play, including changes it made itself,
  /// such as pausing for a phone call.
  ValueListenable<bool> get playing;

  Duration get position;

  /// Emits after a seek or any other jump in [position].
  Stream<Duration> get positions;

  Future<void> load(
    EngineItem item, {
    Duration position = Duration.zero,
    required bool play,
  });
  Future<void> setNext(EngineItem? item);

  /// Changes the gain of [path], at once where it is playing.
  Future<void> setGain(String path, double gain);

  Future<void> play();
  Future<void> pause();

  /// [gains] in dB for [equalizerBands], or null for none.
  Future<void> setEqualizer(List<double>? gains);

  /// Whether [play] and [pause] fade the sound in and out.
  set fades(bool on);

  /// Whether silence is cut from the start of songs, and long silence cut
  /// short elsewhere.
  Future<void> setSkipSilence(bool on);
  Future<void> seek(Duration position);

  /// [volume] runs from 0 to 1.
  Future<void> setVolume(double volume);

  /// The outputs to choose from, besides the system's default.
  ValueListenable<List<AudioOutput>> get outputs;

  /// Null follows the system's default.
  Future<void> setOutput(String? name);
  Future<void> stop();
  Future<void> dispose();
}

class MpvEngine implements AudioEngine {
  MpvEngine._(this.player) {
    _subscriptions = [
      player.stream.hook.listen(_onHook),
      player.stream.playlist.listen(_onPlaylist),
      player.stream.playWhenReady.listen((v) => _playing.value = v),
      player.stream.completed.listen((v) {
        if (v) _ended.add(null);
      }),
      player.stream.position.listen((p) => _positions.add(p)),
      player.stream.error.listen((e) {
        if (e is EndFileError) _failed.add(e.message);
      }),
      player.stream.audioDevices.listen(_onDevices),
    ];
    _onDevices(player.state.output.audioDevices);
  }

  static Future<MpvEngine> create() async {
    MpvAudioKit.ensureInitialized();
    final player = Player(
      configuration: const PlayerConfiguration(autoPlay: false),
    );
    await player.setAudioClientName('Nazuna');
    await player.setAudioMediaRole(true);
    await player.setGapless(Gapless.weak);
    await player.setPrefetchPlaylist(true);
    await player.registerHook(Hook.load, timeout: const Duration(seconds: 2));
    return MpvEngine._(player);
  }

  final Player player;
  late final List<StreamSubscription<Object?>> _subscriptions;
  final _advanced = StreamController<int>.broadcast();
  final _ended = StreamController<void>.broadcast();
  final _failed = StreamController<String>.broadcast();
  final _positions = StreamController<Duration>.broadcast();
  final _playing = ValueNotifier(false);
  final _outputs = ValueNotifier<List<AudioOutput>>(const []);
  int? _current;
  Future<void> _last = Future.value();

  /// mpv's playlist has no transactions, so edits must not interleave.
  Future<void> _serial(Future<void> Function() action) =>
      _last = _last.catchError((_) {}).then((_) => action());

  final _gains = <String, double>{};
  Future<void> _lastGain = Future.value();

  /// Keeps a gain change and the load hook from reading the open file before
  /// the other applies its gain. Apart from [_serial], whose commands may wait
  /// on the hook.
  Future<void> _gainLock(Future<void> Function() action) =>
      _lastGain = _lastGain.catchError((_) {}).then((_) => action());

  Media _media(EngineItem item, [Duration? start]) {
    _gains[item.path] = item.gain;
    if (start == null || start == Duration.zero) {
      _resumed.remove(item.path);
    } else {
      _resumed.add(item.path);
    }
    return Media(
      Uri.file(item.path).toString(),
      start: start == Duration.zero ? null : start,
      extras: {'token': item.token},
    );
  }

  /// mpv's own ReplayGain acts on its output buffer, so the next song's gain
  /// would already change the last quarter second of this one. When this hook
  /// runs, the previous song is fully filtered, so a new chain starts exactly
  /// at the seam.
  Future<void> _onHook(MpvHookEvent event) async {
    try {
      await _gainLock(() async => _applyGain(await _openPath(), start: true));
    } finally {
      await player.continueHook(event.id);
    }
  }

  /// The file mpv has open. The kit's copy of the playlist may lag behind a
  /// song just opened.
  Future<String> _openPath() async {
    final path = await player.getRawProperty('path') ?? '';
    return path.startsWith('file:') ? Uri.parse(path).toFilePath() : path;
  }

  /// [start] is for a file just opened: mpv rebuilds the chain at a seek, and
  /// would then trim from wherever it lands as if it were the start.
  Future<void> _applyGain(String path, {bool start = false}) {
    final gain = _gains[path] ?? 1.0;
    final equalizer = _equalizer;
    _trimsStart = start && _skipSilence && !_resumed.contains(path);
    return player.setAudioEffects([
      if (_skipSilence)
        _trimsStart ? _silence.copyWith(startPeriods: 1) : _silence,
      if (gain != 1.0)
        AevalEffect(exprs: 'val(ch)*$gain', channelLayout: 'same'),
      if (equalizer != null)
        for (final (i, band) in equalizerBands.indexed)
          EqualizerEffect(
            frequency: band.toDouble(),
            gain: equalizer[i],
            width: 1,
            widthType: EqualizerWidthType.o,
          ),
    ]);
  }

  /// Quieter than -60 dBFS is silence. Silence at the start goes, and longer
  /// than 2 s elsewhere is cut to 2 s, since only at the end of the file is
  /// it known to be the end of the song. The original times are kept, so
  /// the position skips over what is cut rather than falls behind.
  static const _silence = SilenceremoveEffect(
    startThreshold: 0.001,
    stopPeriods: -1,
    stopThreshold: 0.001,
    stopDuration: Duration(seconds: 2),
    timestamp: SilenceremoveTimestamp.copy,
  );

  /// mpv lists the devices of every driver it has, the one it uses first.
  void _onDevices(List<Device> devices) {
    final named = devices.where((d) => d.name.contains('/'));
    final driver = named.firstOrNull?.name.split('/').first;
    _outputs.value = [
      for (final d in named)
        if (d.name.startsWith('$driver/'))
          (name: d.name, description: d.description),
    ];
    _applyOutput();
  }

  String? _wantedOutput;
  String _output = Device.auto.name;

  /// Some drivers play nothing on a device that is gone, so the default
  /// stands in until it is back.
  Future<void> _applyOutput() async {
    final wanted = _wantedOutput;
    final name = _outputs.value.any((o) => o.name == wanted)
        ? wanted!
        : Device.auto.name;
    if (name == _output) return;
    _output = name;
    try {
      await player.setAudioDevice(Device(name: name, description: name));
    } on Object catch (e) {
      debugPrint('Could not switch the audio output to $name: $e');
    }
  }

  static int? _tokenAt(Playlist playlist) =>
      playlist.index < 0 || playlist.index >= playlist.items.length
      ? null
      : playlist.items[playlist.index].extras?['token'] as int?;

  void _onPlaylist(Playlist playlist) {
    final token = _tokenAt(playlist);
    // Tokens only grow, so a smaller one is a late report of a list that was
    // since replaced.
    if (token == null || token <= (_current ?? 0)) return;
    _current = token;
    _advanced.add(token);
  }

  @override
  Stream<int> get advanced => _advanced.stream;
  @override
  Stream<void> get ended => _ended.stream;
  @override
  Stream<String> get failed => _failed.stream;
  @override
  ValueListenable<bool> get playing => _playing;
  @override
  Duration get position => player.state.playback.position;
  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Future<void> load(
    EngineItem item, {
    Duration position = Duration.zero,
    required bool play,
  }) => _serial(() {
    _current = item.token;
    return player.open(_media(item, position), play: play);
  });

  @override
  Future<void> setNext(EngineItem? item) => _serial(() async {
    // One command, because mpv may move on to the next song between two.
    // The kit's own method also forgets the media of a song just opened.
    await player.sendRawCommand(['playlist-clear']);
    if (item != null) await player.add(_media(item));
  });

  List<double>? _equalizer;

  @override
  Future<void> setEqualizer(List<double>? gains) => _gainLock(() async {
    if (listEquals(gains, _equalizer)) return;
    _equalizer = gains;
    await _applyGain(await _openPath());
    // Room for the bands raised the most, so they do not clip.
    final top = gains?.fold(0.0, (top, g) => g > top ? g : top) ?? 0;
    await player.setVolumeGain(-top);
  });

  bool _skipSilence = false;
  bool _trimsStart = false;

  /// Files opened part way through, whose start is not to be trimmed.
  final _resumed = <String>{};

  @override
  Future<void> setSkipSilence(bool on) => _gainLock(() async {
    if (on == _skipSilence) return;
    _skipSilence = on;
    await _applyGain(await _openPath());
  });

  @override
  Future<void> setGain(String path, double gain) => _gainLock(() async {
    if (_gains[path] == gain) return;
    _gains[path] = gain;
    if (await _openPath() == path) await _applyGain(path);
  });

  double _volume = 1;
  @override
  bool fades = true;

  static const _fade = Duration(milliseconds: 150);

  /// How long sound takes to come out after mpv makes it, so that a fade out
  /// is heard to the end before pausing.
  static const _latency = Duration(milliseconds: 120);

  Future<void> _ramp(double from, double to) async {
    const steps = 10;
    for (var i = 1; i <= steps; i++) {
      final level = from + (to - from) * i / steps;
      await player.setVolume(_volume * level * 100);
      await Future<void>.delayed(_fade ~/ steps);
    }
  }

  @override
  Future<void> play() => _serial(() async {
    if (!fades || _playing.value) return player.play();
    await player.setVolume(0);
    await player.play();
    await _ramp(0, 1);
  });

  @override
  Future<void> pause() => _serial(() async {
    if (fades && _playing.value) {
      await _ramp(1, 0);
      await Future<void>.delayed(_latency);
    }
    await player.pause();
    await player.setVolume(_volume * 100);
  });
  @override
  Future<void> seek(Duration position) => _serial(() async {
    if (_trimsStart) {
      await _gainLock(() async => _applyGain(await _openPath()));
    }
    await player.seek(position, exact: true);
  });
  @override
  Future<void> setVolume(double volume) {
    _volume = volume;
    return player.setVolume(volume * 100);
  }

  @override
  ValueListenable<List<AudioOutput>> get outputs => _outputs;
  @override
  Future<void> setOutput(String? name) {
    _wantedOutput = name;
    return _applyOutput();
  }

  @override
  Future<void> stop() => _serial(player.stop);

  @override
  Future<void> dispose() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    await player.dispose();
  }
}
