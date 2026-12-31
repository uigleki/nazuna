import '../data/database.dart';
import '../data/stats.dart';
import '../model/song.dart';

/// Measures how long each song is listened to, for the stats.
class ListenTracker {
  ListenTracker(this._stats, this._clock);

  final PlayStats _stats;

  /// Runs while the song does, since [_heard].
  final Stopwatch _clock;
  Listen? _listen;

  /// What was heard before [_clock] last started over.
  Duration _heard = Duration.zero;
  double _speed = 1;

  /// The item of the engine that is listened to.
  int? _token;

  set running(bool value) => value ? _clock.start() : _clock.stop();

  set speed(double value) {
    _heard = _time;
    _clock.reset();
    _speed = value;
  }

  /// How much of the song was heard, however fast, as half of it counts as a play.
  Duration get _time => _heard + _clock.elapsed * _speed;

  /// Starts measuring how long the item [token] is listened to, after the one before it was [left].
  void hear(int? token, Song? song, {PlayEnding left = PlayEnding.stopped}) {
    if (token == _token) return;
    _listen?.ending = left;
    save();
    _token = token;
    _listen = song == null ? null : Listen(song);
    _heard = Duration.zero;
    _clock.reset();
  }

  void save() {
    if (_measured() case final listen?) _stats.save(listen);
  }

  /// What saves the song so far, as [PlayStats.saving] does, or null when there is nothing to save.
  Future<void> Function()? saving() {
    final listen = _measured();
    return listen == null ? null : _stats.saving(listen);
  }

  /// The song as heard so far, or null when it is not worth saving.
  Listen? _measured() {
    final listen = _listen?..time = _time;
    if (listen == null) return null;
    // Passing through songs on the way to another is not listening.
    if (listen.time < const Duration(seconds: 1) && !listen.played) return null;
    return listen;
  }
}
