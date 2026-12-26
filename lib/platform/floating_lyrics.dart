import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../artwork/artwork.dart';
import '../data/settings.dart';
import '../library/lyrics.dart';
import '../library/song.dart';
import '../playback/lyrics_controller.dart';
import '../playback/player.dart';

/// The lyrics window Android shows over other apps.
/// The window itself is native and keeps time on its own, so it is told only what changes.
class FloatingLyrics {
  FloatingLyrics(this._settings, this._player, this._lyrics, this._artwork);

  static const _channel = MethodChannel('nazuna/floating_lyrics');

  final Settings _settings;
  final PlayerController _player;
  final LyricsController _lyrics;
  final ArtworkController _artwork;
  Map<String, Object?>? _configured;

  /// The playback the window was last told of, to tell when it has drifted.
  var _sent = (position: Duration.zero, playing: false, speed: 1.0);
  final _sinceSent = Stopwatch();

  /// The player corrects its clock from the engine without notifying.
  Timer? _drift;

  void start() {
    _channel.setMethodCallHandler(_onCall);
    _settings.addListener(_configure);
    _artwork.addListener(_configure);
    _lyrics.addListener(_sendLyrics);
    _player.addListener(_onPlayer);
    _player.jumps.listen((_) => _sendPlayback());
    _configure();
    _sendLyrics();
    _onPlayer();
  }

  /// Turns the window on, after the user grants the overlay permission if it is missing.
  Future<void> turnOn() async {
    final granted = await _channel.invokeMethod<bool>('askOverlay') ?? false;
    if (granted) _settings.floatingLyrics = true;
  }

  Future<void> toggle() async {
    if (_settings.floatingLyrics) {
      _settings.floatingLyrics = false;
    } else {
      await turnOn();
    }
  }

  Future<Object?> _onCall(MethodCall call) async {
    final args = call.arguments as Map?;
    switch (call.method) {
      case 'moved':
        _settings.floatingPosition = (
          (args!['x'] as num).toDouble(),
          (args['y'] as num).toDouble(),
        );
      case 'locked':
        _settings.floatingLocked = args!['value'] as bool;
      case 'closed':
        _settings.floatingLyrics = false;
      case 'previous':
        await _player.previous();
      case 'toggle':
        await _player.toggle();
      case 'next':
        await _player.next();
    }
    return null;
  }

  void _configure() {
    final (x, y) = _settings.floatingPosition;
    final config = {
      'on': _settings.floatingLyrics,
      'locked': _settings.floatingLocked,
      'x': x,
      'y': y,
      'size': _settings.floatingSize,
      'color': _settings.floatingColor ?? _artwork.colors.floating.toARGB32(),
      'language': _settings.language,
    };
    if (mapEquals(config, _configured)) return;
    _configured = config;
    _channel.invokeMethod('configure', config);
  }

  void _sendLyrics() {
    _channel.invokeMethod(
      'lyrics',
      floatingLyricsMessage(_lyrics.song, _lyrics.lyrics),
    );
  }

  /// Corrects the window when its clock no longer matches the player's, as after a pause, a new song, or a song starting over.
  void _onPlayer() {
    final expected = _sent.playing
        ? _sent.position + _sinceSent.elapsed * _sent.speed
        : _sent.position;
    final off = (expected - _player.position).inMilliseconds.abs();
    if (_player.playing != _sent.playing ||
        _player.speed != _sent.speed ||
        off > 250) {
      _sendPlayback();
    }
    if (_player.playing) {
      _drift ??= Timer.periodic(const Duration(seconds: 2), (_) => _onPlayer());
    } else {
      _drift?.cancel();
      _drift = null;
    }
  }

  void _sendPlayback() {
    _sent = (
      position: _player.position,
      playing: _player.playing,
      speed: _player.speed,
    );
    _sinceSent
      ..reset()
      ..start();
    _channel.invokeMethod('playback', {
      'position': _sent.position.inMilliseconds,
      'playing': _sent.playing,
      'speed': _sent.speed,
    });
  }
}

/// What the window shows for [song]: its timed lines, or else a line naming the song.
/// Null when nothing is loaded.
Map<String, Object?>? floatingLyricsMessage(Song? song, Lyrics? lyrics) {
  if (song == null) return null;
  return {
    'title': song.artist.isEmpty
        ? song.title
        : '${song.title} - ${song.artist}',
    'duration': song.duration.inMilliseconds,
    'lines': lyrics == null || !lyrics.timed
        ? const <Object>[]
        : [
            for (final line in lyrics.lines)
              [
                line.time!.inMilliseconds,
                line.text,
                for (final (:time, :at) in line.marks) ...[
                  time.inMilliseconds,
                  at,
                ],
              ],
          ],
  };
}
