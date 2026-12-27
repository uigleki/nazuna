import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';

import '../model/equalizer.dart';

/// One file handed to the engine.
/// [token] identifies the queue entry, so the same file can appear twice.
class EngineItem {
  const EngineItem({
    required this.token,
    required this.path,
    this.gain = 1,
    this.start = Duration.zero,
    this.end,
  });

  final int token;
  final String path;

  /// Linear ReplayGain factor, already limited so that peaks don't clip.
  final double gain;

  /// Where the item opens.
  final Duration start;

  /// Where the item ends, if before the end of the file.
  final Duration? end;
}

/// The token of an item that could not be played, or not to its end if it had [started].
typedef EngineFailure = ({int token, bool started});

/// An audio output, by mpv's name for it and the system's description.
typedef AudioOutput = ({String name, String description});

/// What mpv opens the file at [path] by.
/// It reads the server of a network share out of no URL, and a Windows path can't be taken for one.
String mediaUri(String path) =>
    Platform.isWindows ? path : Uri.file(path).toString();

/// Plays one item and, gaplessly, the one queued behind it.
/// The queue itself belongs to the caller.
abstract interface class AudioEngine {
  /// Emits the token of an item that started by following the previous one.
  Stream<int> get advanced;

  /// Emits when the current item finished and nothing was queued behind it.
  Stream<void> get ended;

  /// Emits when an item could not be played, which may be one replaced since.
  Stream<EngineFailure> get failed;

  /// Whether the engine intends to play, including changes it made itself, such as pausing for a phone call.
  ValueListenable<bool> get playing;

  Duration get position;

  /// Emits after a seek or any other jump in [position].
  Stream<Duration> get positions;

  Future<void> load(EngineItem item, {required bool play});
  Future<void> setNext(EngineItem? item);

  /// Moves the end of the item [token], if it is playing.
  Future<void> setEnd(int token, Duration? end);

  /// Changes the gain of [path], at once where it is playing.
  Future<void> setGain(String path, double gain);

  Future<void> play();

  /// Fades out over [fade] if given, counting as [playing] until then, else as [fades] says.
  Future<void> pause({Duration? fade});

  /// [gains] in dB for [equalizerBands], or null for none.
  Future<void> setEqualizer(List<double>? gains);

  /// Whether [play] and [pause] fade the sound in and out.
  set fades(bool on);

  Future<void> seek(Duration position);

  /// [volume] runs from 0 to 1.
  Future<void> setVolume(double volume);

  /// How fast to play, where 1 is normal; the pitch stays.
  Future<void> setSpeed(double speed);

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
      player.stream.playWhenReady.listen((_) => _syncPlaying()),
      player.stream.completed.listen((v) {
        if (v) _ended.add(null);
      }),
      player.stream.position.listen(_positions.add),
      player.stream.endFile.listen(_onEndFile),
      player.stream.audioDevices.listen(_onDevices),
    ];
    _onDevices(player.state.output.audioDevices);
  }

  static Future<MpvEngine> create() async {
    MpvAudioKit.ensureInitialized();
    final player = Player();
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
  final _failed = StreamController<EngineFailure>.broadcast();
  final _positions = StreamController<Duration>.broadcast();
  final _playing = ValueNotifier(false);
  final _outputs = ValueNotifier<List<AudioOutput>>(const []);
  int? _current;
  Future<void> _last = Future.value();

  /// mpv's playlist has no transactions, so edits must not interleave.
  Future<void> _serial(Future<void> Function() action) {
    _waiting++;
    return _last = _last.catchError((_) {}).then((_) {
      _waiting--;
      return action();
    });
  }

  /// How many edits wait for the one under way.
  int _waiting = 0;

  /// How many of the edits still to finish play or pause.
  int _intents = 0;

  bool get _mpvPlays => player.state.playback.playWhenReady;

  /// Shows what was asked for at once, as a fade or other edits may hold mpv up.
  Future<void> _intend(bool playing, Future<void> Function() action) async {
    _intents++;
    _playing.value = playing;
    try {
      await _serial(action);
    } finally {
      _intents--;
      _syncPlaying();
    }
  }

  void _syncPlaying() {
    if (_intents == 0) _playing.value = _mpvPlays;
  }

  final _gains = <String, double>{};
  Future<void> _lastGain = Future.value();

  /// Keeps a gain change and the load hook from reading the open file before the other applies its gain.
  /// Apart from [_serial], whose commands may wait on the hook.
  Future<void> _gainLock(Future<void> Function() action) =>
      _lastGain = _lastGain.catchError((_) {}).then((_) => action());

  Media _media(EngineItem item) {
    _gains[item.path] = item.gain;
    var end = item.end;
    if (end != null && end <= item.start) end = null;
    return Media(
      mediaUri(item.path),
      start: item.start > Duration.zero ? item.start : null,
      end: end,
      extras: {'token': item.token},
    );
  }

  /// mpv's own ReplayGain acts on its output buffer, so the next song's gain would already change the last quarter second of this one.
  /// When this hook runs, the previous song is fully filtered, so a new chain starts exactly at the seam.
  Future<void> _onHook(MpvHookEvent event) async {
    try {
      await _gainLock(() async => _applyGain(await _openPath()));
    } finally {
      await player.continueHook(event.id);
    }
  }

  /// The file mpv has open.
  /// The kit's copy of the playlist may lag behind a song just opened.
  Future<String> _openPath() async {
    final path = await player.getRawProperty('path') ?? '';
    return path.startsWith('file:') ? Uri.parse(path).toFilePath() : path;
  }

  /// The rates the equalizer runs at, to which a song at any other is resampled.
  /// A band at half the rate is unstable, which plays as noise at full volume, or not at all.
  static const _equalizedRates =
      '44100|48000|64000|88200|96000|128000|176400|192000|352800|384000|705600|768000';

  Future<void> _applyGain(String path) {
    final gain = _gains[path] ?? 1.0;
    final equalizer = _equalizer;
    return player.setAudioEffects([
      if (gain != 1.0)
        AevalEffect(exprs: 'val(ch)*$gain', channelLayout: 'same'),
      if (equalizer != null) ...[
        const AformatEffect(sampleRates: _equalizedRates),
        for (final (i, band) in equalizerBands.indexed)
          EqualizerEffect(
            frequency: band.toDouble(),
            gain: equalizer[i],
            width: 1,
            widthType: EqualizerWidthType.o,
          ),
      ],
    ]);
  }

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

  /// Some drivers play nothing on a device that is gone, so the default stands in until it is back.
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

  void _onEndFile(MpvFileEndedEvent event) {
    final token = event.media?.extras?['token'] as int?;
    if (event.error >= 0 || token == null) return;
    // mpv reports events before the properties they changed, so the list may still be at the song before.
    _follow(token);
    // A file that does not open has no position.
    _failed.add((token: token, started: event.position != null));
  }

  static int? _tokenAt(Playlist playlist) =>
      playlist.index < 0 || playlist.index >= playlist.items.length
      ? null
      : playlist.items[playlist.index].extras?['token'] as int?;

  void _onPlaylist(Playlist playlist) => _follow(_tokenAt(playlist));

  void _follow(int? token) {
    // Tokens only grow, so a smaller one is a late report of a list that was since replaced.
    if (token == null || token <= (_current ?? 0)) return;
    _current = token;
    _advanced.add(token);
  }

  @override
  Stream<int> get advanced => _advanced.stream;
  @override
  Stream<void> get ended => _ended.stream;
  @override
  Stream<EngineFailure> get failed => _failed.stream;
  @override
  ValueListenable<bool> get playing => _playing;
  @override
  Duration get position => player.state.playback.position;
  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Future<void> load(EngineItem item, {required bool play}) => _intend(play, () {
    _current = item.token;
    return player.open(_media(item), play: play);
  });

  @override
  Future<void> setNext(EngineItem? item) => _serial(() async {
    // One command, because mpv may move on to the next song between two.
    // The kit's own method also forgets the media of a song just opened.
    await player.sendRawCommand(['playlist-clear']);
    if (item == null) return;
    await player.add(_media(item));
    // The kit turns off the previous button and key of the desktop at the first of several entries.
    // This one stands in for the songs before, and is never played.
    if (!Platform.isAndroid && _current != null) {
      await player.insert(0, const Media('null://'));
    }
  });

  @override
  Future<void> setEnd(int token, Duration? end) => _serial(() async {
    if (_current != token) return;
    await player.setRawProperty(
      'file-local-options/end',
      end == null ? 'none' : '${end.inMicroseconds / 1e6}',
    );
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

  @override
  Future<void> setGain(String path, double gain) => _gainLock(() async {
    if (_gains[path] == gain) return;
    _gains[path] = gain;
    if (await _openPath() == path) await _applyGain(path);
  });

  double _volume = 1;

  /// How far a fade has turned [_volume] down.
  double _level = 1;

  Future<void> _applyVolume() => player.setVolume(_volume * _level * 100);

  @override
  bool fades = true;

  static const _fade = Duration(milliseconds: 150);

  /// How long sound takes to come out after mpv makes it, so that a fade out is heard to the end before pausing.
  static const _latency = Duration(milliseconds: 120);

  Future<void> _ramp(double to, [Duration time = _fade]) async {
    const step = Duration(milliseconds: 15);
    final from = _level;
    final steps = time.inMilliseconds ~/ step.inMilliseconds;
    for (var i = 1; i <= steps; i++) {
      // A long fade holds nothing up, and the system's controls pause around the queue of edits
      if (time > _fade) {
        if (!_mpvPlays) return;
        if (_waiting > 0) return _ramp(to);
      }
      _level = from + (to - from) * i / steps;
      await _applyVolume();
      await Future<void>.delayed(step);
    }
  }

  @override
  Future<void> play() => _intend(true, () async {
    if (!fades || _mpvPlays) return player.play();
    _level = 0;
    await _applyVolume();
    await player.play();
    await _ramp(1);
  });

  @override
  Future<void> pause({Duration? fade}) => fade == null
      ? _intend(false, () => _pause(fades ? _fade : null))
      : _serial(() => _pause(fade));

  Future<void> _pause(Duration? fade) async {
    if (fade != null && _mpvPlays) {
      await _ramp(0, fade);
      await Future<void>.delayed(_latency);
    }
    await player.pause();
    _level = 1;
    await _applyVolume();
  }

  @override
  Future<void> seek(Duration position) =>
      _serial(() => player.seek(position, exact: true));
  @override
  Future<void> setVolume(double volume) {
    _volume = volume;
    return _applyVolume();
  }

  @override
  Future<void> setSpeed(double speed) => player.setRate(speed);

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
