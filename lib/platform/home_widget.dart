import 'dart:async';

import 'package:flutter/services.dart';

import '../artwork/covers.dart';
import '../library/song.dart';
import '../playback/player.dart';

/// The widget on Android's home screen.
/// It is drawn natively from what it was last told, also while the app is gone.
class HomeWidget {
  HomeWidget(this._player);

  static const _channel = MethodChannel('nazuna/home_widget');

  final PlayerController _player;
  Object? _shown;

  /// Emits when the user taps the song, to see the player.
  /// Holds on to a tap from before there is a window.
  Stream<void> get opened => _opened.stream;
  final _opened = StreamController<void>();

  /// Starts once the queue is restored, as a tap may have started the app only to play it on.
  Future<void> start() async {
    _channel.setMethodCallHandler((call) => _onCall(call.method));
    final waiting = await _channel.invokeListMethod<String>('listen') ?? [];
    // Playing comes last, as a song skipped to would load paused before the engine says that it plays
    for (final command in waiting.where((c) => c != 'toggle')) {
      await _onCall(command);
    }
    if (waiting.contains('toggle')) await _onCall('toggle');
    _player.addListener(_update);
    _update();
  }

  Future<void> _onCall(String command) async {
    switch (command) {
      case 'toggle':
        await _player.toggle();
      case 'previous':
        await _player.previous();
      case 'next':
        await _player.next();
      case 'open':
        _opened.add(null);
      case 'refresh':
        _shown = null;
        _update();
    }
  }

  void _update() {
    final song = _player.song;
    final show = (song?.version, _player.playing);
    if (show == _shown) return;
    _shown = show;
    unawaited(_show(song));
  }

  Future<void> _show(Song? song) async {
    final cover = song == null
        ? null
        : song.hasCover
        ? song.cover
        : song.audioId;
    final needsCover = await _channel.invokeMethod<bool>('show', {
      'title': song?.title,
      'artist': song?.artist,
      'playing': _player.playing,
      'cover': cover,
    });
    if (needsCover != true || song == null) return;
    final bytes = song.hasCover ? await Covers.read(song) : null;
    if (_player.song?.version != song.version) return;
    final (a, b) = placeholderColors(song);
    await _channel.invokeMethod('cover', {
      'cover': cover,
      'bytes': bytes,
      'missing': !song.hasCover,
      'colors': [a.toARGB32(), b.toARGB32()],
    });
  }
}
