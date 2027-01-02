import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../data/settings.dart';
import '../library/lyrics.dart';
import '../library/tags/read_tags.dart';
import '../model/song.dart';
import 'player.dart';

/// Where lyrics outside the music files come from on this platform.
abstract interface class LyricsSource {
  /// Reads the `.lrc` file beside [song].
  Future<String?> sidecarLyrics(Song song);
}

/// Loads the lyrics of whatever is playing.
class LyricsController extends ChangeNotifier {
  LyricsController(this._player, this._source, this._settings)
    : _tree = _settings.lyricsTree {
    _player.addListener(_update);
    _settings.addListener(_onSettings);
    _update();
  }

  final PlayerController _player;
  final LyricsSource _source;
  final Settings _settings;
  String? _tree;
  Song? _song;
  Lyrics? _lyrics;
  bool _read = false;
  int _loads = 0;
  int _loading = 0;

  /// Whether no lyrics are being read, not even those of a song skipped since.
  @visibleForTesting
  bool get idle => _loading == 0;

  /// The song [lyrics] belongs to.
  Song? get song => _song;
  Lyrics? get lyrics => _lyrics;

  /// Whether the song is known to have no lyrics, rather than still being read.
  bool get missing => _read && _lyrics == null;

  void _update() {
    final song = _player.song;
    if (song?.version == _song?.version) return;
    _song = song;
    _lyrics = null;
    _read = false;
    final load = ++_loads;
    notifyListeners();
    if (song != null) unawaited(_load(song, load));
  }

  void _onSettings() {
    if (_tree == _settings.lyricsTree) return;
    _tree = _settings.lyricsTree;
    _song = null;
    _update();
  }

  Future<void> _load(Song song, int load) async {
    Lyrics? lyrics;
    _loading++;
    try {
      lyrics = await _readEmbedded(song.path);
      lyrics ??= Lyrics.parse(await _source.sidecarLyrics(song));
    } on Object {
      // A file that went away has no lyrics to show
    } finally {
      _loading--;
    }
    if (load != _loads) return;
    _lyrics = lyrics;
    _read = true;
    notifyListeners();
  }

  static Future<Lyrics?> _readEmbedded(String path) => Isolate.run(() {
    final tags = readTags(path);
    final found = [
      for (final key in const ['SYNCEDLYRICS', 'LYRICS', 'UNSYNCEDLYRICS'])
        for (final text in tags.all(key)) ?Lyrics.parse(text),
    ];
    return found.where((l) => l.timed).firstOrNull ?? found.firstOrNull;
  });

  @override
  void dispose() {
    _player.removeListener(_update);
    _settings.removeListener(_onSettings);
    // Lyrics still being read have no one to tell anymore
    _loads++;
    super.dispose();
  }
}
