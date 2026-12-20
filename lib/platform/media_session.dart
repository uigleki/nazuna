import 'package:mpv_audio_kit/mpv_audio_kit.dart';

import '../data/collections.dart';
import '../playback/player.dart';

/// The media notification, lock screen, headset buttons, and audio focus on Android, and the media keys and controls of the desktop.
/// The engine applies play, pause, and seek by itself.
class SystemMediaSession {
  SystemMediaSession(this._engine, this._player, this._collections);

  final Player _engine;
  final PlayerController _player;
  final Collections _collections;
  MediaSession? _last;

  void start() {
    _engine.stream.mediaSessionCommands.listen((command) {
      switch (command) {
        case MediaSessionCommandNext():
          _player.next();
        case MediaSessionCommandPrevious():
          _player.previous();
        case MediaSessionCommandSeekTo(:final position):
          _player.followSeek(position);
        case MediaSessionCommandSeekBy(:final offset):
          _player.followSeek(_player.position + offset);
        case MediaSessionCommandLike():
          final song = _player.song;
          if (song != null) _collections.toggleFavorite(song);
        case _:
          break;
      }
    });
    _player.addListener(_update);
    _collections.addListener(_update);
    _update();
  }

  void _update() {
    final song = _player.song;
    final session = song == null
        ? null
        : MediaSession(
            title: song.title,
            artist: song.artist,
            album: song.album,
            duration: song.duration,
            appName: 'Nazuna',
            desktopEntry: 'io.github.uigleki.nazuna',
            isFavorite: _collections.isFavorite(song),
            // The engine only knows the songs around the current one
            autoApplyPlaylistNavigation: false,
            actions: const {
              MediaAction.play,
              MediaAction.pause,
              MediaAction.playPause,
              MediaAction.previous,
              MediaAction.next,
              MediaAction.seek,
              MediaAction.like,
            },
          );
    if (session == _last) return;
    _last = session;
    _engine.setMediaSession(session);
  }
}
