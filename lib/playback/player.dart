import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/foundation.dart';

import '../data/database.dart';
import '../data/debouncer.dart';
import '../data/settings.dart';
import '../data/stats.dart';
import '../library/analysis.dart';
import '../library/library.dart';
import '../model/equalizer.dart';
import '../model/loudness.dart';
import '../model/repeat_mode.dart';
import '../model/song.dart';
import 'analyzer.dart';
import 'engine.dart';
import 'queue.dart';

/// Joins the queue, the engine, and the saved session.
class PlayerController extends ChangeNotifier {
  PlayerController({
    required AudioEngine engine,
    required this.library,
    required this.settings,
    required this.stats,
    required this._database,
    PlayQueue? queue,
    Analyzer? analyzer,
    Stopwatch Function() stopwatch = Stopwatch.new,
  }) : _engine = engine,
       _sinceAnchor = stopwatch(),
       _listening = stopwatch(),
       _analyzer = analyzer,
       queue = queue ?? PlayQueue() {
    _subscriptions = [
      engine.advanced.listen(_onAdvanced),
      engine.ended.listen((_) => _onEnded()),
      engine.failed.listen((_) => _onFailed()),
      engine.positions.listen(_onPosition),
    ];
    engine.playing.addListener(_onPlaying);
    library.addListener(_onLibrary);
    settings.addListener(_onSettings);
    _analyzer
      ?..onAnalyzed = library.setAnalyzed
      ..needsSound = (song) => library.soundOf(song) == null;
    analyzer?.addListener(_onAnalysis);
    engine
      ..setVolume(settings.volume)
      ..setEqualizer(settings.equalizer.applied)
      ..fades = settings.fades;
    if (_output != null) engine.setOutput(_output);
  }

  final AudioEngine _engine;
  final Analyzer? _analyzer;
  final Library library;
  final Settings settings;
  final PlayStats stats;
  final PlayQueue queue;
  final Database _database;
  late final List<StreamSubscription<Object?>> _subscriptions;
  late ReplayGain _replayGain = settings.replayGain;
  late String? _output = settings.output;

  late final _saveQueue = Debouncer(const Duration(milliseconds: 500), _save);

  /// The songs and original positions last saved.
  (List<int>, List<int>) _saved = (const [], const []);

  /// Whether the queue may differ from [_saved].
  bool _moved = true;
  Timer? _positionSaver;

  int _token = 0;

  /// Counts what the user chose to play, so that a file found late does not replace a newer choice.
  int _choice = 0;

  /// The entry behind each token still in the engine, with where the engine was told it starts and ends.
  final _loaded = <int, ({QueueEntry entry, Duration start, Duration? end})>{};

  /// What the engine was told to play next.
  /// The file may be renamed or retagged while it waits, or its sound be found.
  (QueueEntry, SongVersion, Duration, Duration?)? _queuedNext;

  /// The songs the queue was last compared with.
  /// One missing from the queue since was removed by the user.
  Set<int> _known = const {};
  bool _restoring = false;

  /// Whether to play on after a failure, which itself stops the engine.
  bool _playOn = false;
  int _failures = 0;

  Duration _anchor = Duration.zero;
  final Stopwatch _sinceAnchor;

  Timer? _sleep;
  DateTime? _sleepAt;
  bool _finishSong = false;
  bool _stopAfterCurrent = false;

  /// Emits when playback jumps, for what follows the position on its own clock.
  Stream<Duration> get jumps => _jumps.stream;
  final _jumps = StreamController<Duration>.broadcast();

  /// Emits a message for a song that could not be played.
  Stream<String> get problems => _problems.stream;
  final _problems = StreamController<String>.broadcast();

  Song? get song => queue.current?.song;
  bool get playing => _engine.playing.value;

  /// Whether the sleep timer is fading the music out.
  bool _fading = false;

  /// Whether a song skipped to plays, which must not undo the sleep timer.
  bool get _keepsPlaying => playing && !_fading;

  Duration get duration => song?.duration ?? Duration.zero;
  double get volume => settings.volume;

  /// Read every frame, so it runs on between the engine's reports.
  Duration get position {
    final at = _anchor + _sinceAnchor.elapsed * _speed;
    final end = duration;
    return end > Duration.zero && at > end ? end : at;
  }

  // --- Transport ---------------------------------------------------------

  Future<void> playSongs(
    List<Song> songs, {
    int start = 0,
    bool? shuffle,
    bool isLibrary = false,
  }) async {
    if (songs.isEmpty) return;
    _choice++;
    queue.setAll(songs, start: start, shuffle: shuffle, isLibrary: isLibrary);
    await _load(play: true, left: PlayEnding.skipped);
  }

  /// Plays all of [songs] in random order, from a random one.
  Future<void> shuffleSongs(List<Song> songs, {bool isLibrary = false}) {
    if (songs.isEmpty) return Future.value();
    final start = math.Random().nextInt(songs.length);
    return playSongs(songs, start: start, shuffle: true, isLibrary: isLibrary);
  }

  /// Plays files another app opened.
  Future<void> open(List<OpenedFile> files) async {
    final choice = ++_choice;
    final songs = <Song>[];
    for (final file in files) {
      final song = await library.find(file.matches);
      song == null ? _problems.add(file.name) : songs.add(song);
    }
    if (choice == _choice) await playSongs(songs);
  }

  Future<void> _load({
    required bool play,
    Duration position = Duration.zero,
    PlayEnding left = PlayEnding.stopped,
  }) async {
    final entry = queue.current;
    if (entry == null) return;
    _stopAfterCurrent = false;
    _playOn = play;
    _loaded.clear();
    _queuedNext = null;
    final at = position == Duration.zero
        ? _soundOf(entry.song)?.start ?? Duration.zero
        : position;
    _setAnchor(at, running: false);
    _jumps.add(at);
    _queueChanged();
    final item = _item(entry, start: at);
    _hear(item.token, entry.song, left: left);
    await _engine.load(item, play: play);
    await _syncNext();
  }

  EngineItem _item(QueueEntry entry, {Duration? start}) {
    final token = ++_token;
    final song = entry.song;
    final sound = _soundOf(song);
    final item = EngineItem(
      token: token,
      path: song.path,
      gain: song.loudness.factor(_replayGain),
      start: start ?? sound?.start ?? Duration.zero,
      end: sound?.end,
    );
    _loaded[token] = (entry: entry, start: item.start, end: item.end);
    return item;
  }

  Future<void> _syncNext() async {
    _syncAnalysis();
    final next = _stopAfterCurrent ? null : queue.upcoming;
    final sound = next == null ? null : _soundOf(next.song);
    final queued = next == null
        ? null
        : (next, next.song.version, sound?.start ?? Duration.zero, sound?.end);
    if (queued != null && queued == _queuedNext) return;
    _queuedNext = queued;
    await _engine.setNext(next == null ? null : _item(next));
  }

  void _queueChanged() {
    _moved = true;
    notifyListeners();
    _syncAnalysis();
    if (!_restoring) _saveQueue();
  }

  // --- Analysis ------------------------------------------------------------

  bool get _showsAnalysis => settings.seekBarStyle != SeekBarStyle.plain;

  /// What is in the current song, once it is known.
  Analysis? get analysis {
    final song = this.song;
    return song == null || !_showsAnalysis ? null : _analyzer?.of(song);
  }

  /// Where the sound of [song] is, when skipping silence.
  Sound? _soundOf(Song song) =>
      settings.skipSilence ? library.soundOf(song) : null;

  /// Where the sound of the current song is, when skipping silence.
  ({Duration start, Duration end})? get sound {
    final song = this.song;
    if (song == null) return null;
    final sound = _soundOf(song);
    return sound == null
        ? null
        : (start: sound.start, end: sound.end ?? song.duration);
  }

  void _syncAnalysis() {
    final analyzer = _analyzer;
    if (analyzer == null) return;
    analyzer.want([
      for (final song in [?queue.current?.song, ?queue.upcoming?.song])
        if (_showsAnalysis ||
            settings.skipSilence && library.soundOf(song) == null)
          song,
    ]);
  }

  void _onAnalysis() {
    _syncEnd();
    _syncNext();
    notifyListeners();
  }

  /// Gives the song playing the end found since it opened, or takes it away.
  void _syncEnd() {
    final token = _heardToken;
    final loaded = _loaded[token];
    if (token == null || loaded == null) return;
    final end = _soundOf(loaded.entry.song)?.end;
    if (end == loaded.end) return;
    _loaded[token] = (entry: loaded.entry, start: loaded.start, end: end);
    _engine.setEnd(token, end);
  }

  Future<void> toggle() => playing ? pause() : play();

  Future<void> play() async {
    if (queue.current == null) {
      return shuffleSongs(library.songs, isLibrary: true);
    }
    if (_loaded.isEmpty) return _load(play: true);
    _playOn = true;
    _fading = false;
    await _engine.play();
  }

  Future<void> pause() {
    _playOn = false;
    return _engine.pause();
  }

  Future<void> next() async {
    if (!queue.skipToNext()) return;
    await _load(play: _keepsPlaying, left: PlayEnding.skipped);
  }

  /// Starts the song over, or goes back when it has only just started.
  Future<void> previous() async {
    final start = sound?.start ?? Duration.zero;
    if (position - start > const Duration(seconds: 3) ||
        !queue.skipToPrevious()) {
      return seek(Duration.zero);
    }
    await _load(play: _keepsPlaying, left: PlayEnding.skipped);
  }

  /// Goes back whatever the position, for a gesture that shows the previous cover.
  Future<void> back() async {
    if (!queue.skipToPrevious()) return;
    await _load(play: _keepsPlaying, left: PlayEnding.skipped);
  }

  Future<void> jumpTo(int index) async {
    _choice++;
    queue.jump(index);
    await _load(play: true, left: PlayEnding.skipped);
  }

  Future<void> seek(Duration to) async {
    to = _held(to);
    if (_loaded.isEmpty) return _load(play: false, position: to);
    followSeek(to);
    await _engine.seek(to);
  }

  Duration _within(Duration to) {
    if (to < Duration.zero) return Duration.zero;
    final end = duration;
    return end > Duration.zero && to > end ? end : to;
  }

  /// Keeps [to] where there is sound, short of the very end, which would end the song at once.
  Duration _held(Duration to) {
    to = _within(to);
    final sound = this.sound;
    if (sound == null) return to;
    final last = sound.end - const Duration(milliseconds: 500);
    if (to > last) to = last;
    return to < sound.start ? sound.start : to;
  }

  /// Follows a seek that the engine makes or made by itself.
  void followSeek(Duration to) {
    if (_loaded.isEmpty) return;
    if (_held(to) != _within(to)) {
      seek(to);
      return;
    }
    to = _within(to);
    _setAnchor(to, running: playing);
    _jumps.add(to);
    notifyListeners();
    _savePosition();
  }

  void setVolume(double volume) {
    // Repeated steps would otherwise end just short of silence.
    settings.volume = (volume.clamp(0, 1) * 1000).round() / 1000;
    _engine.setVolume(settings.volume);
    notifyListeners();
  }

  static const slowest = 0.5;
  static const fastest = 2.0;

  /// How fast the music plays, which starts at normal every time the app does.
  double get speed => _speed;
  double _speed = 1;

  set speed(double value) {
    // Steps of a twentieth, without what adding them up leaves
    value = (value.clamp(slowest, fastest) * 20).round() / 20;
    if (value == _speed) return;
    _setAnchor(position, running: playing);
    _heard = _heardTime;
    _listening.reset();
    _speed = value;
    _engine.setSpeed(value);
    notifyListeners();
  }

  double _unmuted = 1;

  void toggleMute() {
    if (volume > 0) {
      _unmuted = volume;
      setVolume(0);
    } else {
      setVolume(_unmuted);
    }
  }

  // --- Queue -------------------------------------------------------------

  set shuffle(bool value) {
    queue.shuffle = value;
    _queueChanged();
    _syncNext();
  }

  set repeat(RepeatMode value) {
    queue.repeat = value;
    _queueChanged();
    _syncNext();
  }

  void cycleRepeat() =>
      repeat = RepeatMode.values[(queue.repeat.index + 1) % 3];

  Future<void> _edited(bool wasEmpty) async {
    _queueChanged();
    wasEmpty ? await _load(play: false) : await _syncNext();
  }

  Future<void> playNext(List<Song> songs) {
    final wasEmpty = queue.items.isEmpty;
    queue.playNext(songs);
    return _edited(wasEmpty);
  }

  Future<void> addToQueue(List<Song> songs) {
    final wasEmpty = queue.items.isEmpty;
    queue.add(songs);
    return _edited(wasEmpty);
  }

  /// Returns a function that undoes the removal.
  VoidCallback removeFromQueue(int index) {
    final entry = queue.items[index];
    final wasCurrent = index == queue.index;
    final wasPlaying = playing;
    queue.removeAt(index);
    _queueChanged();
    if (queue.items.isEmpty) {
      _stop();
    } else {
      wasCurrent ? _load(play: wasPlaying) : _syncNext();
    }
    return () {
      final wasEmpty = queue.items.isEmpty;
      queue.putBack(entry, index);
      _edited(wasEmpty);
    };
  }

  void moveInQueue(int from, int to) {
    queue.move(from, to);
    _queueChanged();
    _syncNext();
  }

  void _stop() {
    _hear(null, null);
    _loaded.clear();
    _queuedNext = null;
    _setAnchor(Duration.zero, running: false);
    _engine.stop();
  }

  // --- Engine events -----------------------------------------------------

  void _onAdvanced(int token) {
    final loaded = _loaded[token];
    if (loaded == null) return;
    final entry = loaded.entry;
    _failures = 0;
    _loaded.removeWhere((t, _) => t < token);
    _queuedNext = null;
    queue.advance();
    // The queue may have changed while the engine was already moving on.
    if (!identical(queue.current, entry)) {
      final at = queue.items.indexOf(entry);
      if (at >= 0) queue.jump(at);
    }
    _hear(token, entry.song, left: PlayEnding.finished);
    _setAnchor(loaded.start, running: playing);
    _jumps.add(loaded.start);
    _queueChanged();
    _savePosition();
    _syncEnd();
    _syncNext();
  }

  Future<void> _onEnded() async {
    if (_loaded.isEmpty) return;
    if (_stopAfterCurrent) {
      _clearSleep();
      queue.advance();
    } else if (queue.upcoming != null) {
      // The next song was queued too late for the engine to see it.
      queue.advance();
      return _load(play: true, left: PlayEnding.finished);
    }
    await _load(play: false, left: PlayEnding.finished);
  }

  Future<void> _onFailed() async {
    final failed = song;
    if (failed == null || _loaded.isEmpty) return;
    _problems.add(failed.title);
    // Give up once the whole queue failed, such as when a disk is gone.
    if (++_failures >= queue.items.length || !queue.skipToNext()) {
      _failures = 0;
      await _engine.pause();
      _loaded.clear();
      _queuedNext = null;
      notifyListeners();
      return;
    }
    await _load(play: _playOn);
  }

  void _onPlaying() {
    if (playing) _playOn = true;
    playing ? _listening.start() : _listening.stop();
    _setAnchor(position, running: playing);
    _positionSaver?.cancel();
    _positionSaver = playing
        ? Timer.periodic(const Duration(seconds: 5), (_) => _savePosition())
        : null;
    _savePosition();
    notifyListeners();
  }

  void _onPosition(Duration at) {
    if (_loaded.isEmpty) return;
    if (at > Duration.zero) _failures = 0;
    // Small differences are reporting jitter, which would make lyrics and the progress bar tremble.
    final drift = (at - position).inMilliseconds.abs();
    if (drift > 60) _setAnchor(at, running: playing);
  }

  // --- Listening -----------------------------------------------------------

  int? _heardToken;
  Listen? _listen;
  final Stopwatch _listening;

  /// What was heard before [_listening] last started over.
  Duration _heard = Duration.zero;

  /// How much of the song was heard, however fast, as half of it counts as a play.
  Duration get _heardTime => _heard + _listening.elapsed * _speed;

  /// Starts measuring how long the item [token] is listened to, after the one before it was [left].
  void _hear(int? token, Song? song, {PlayEnding left = PlayEnding.stopped}) {
    if (token == _heardToken) return;
    _listen?.ending = left;
    _saveListen();
    _heardToken = token;
    _listen = song == null ? null : Listen(song);
    _heard = Duration.zero;
    _listening.reset();
  }

  void _saveListen() {
    final listen = _listen?..time = _heardTime;
    if (listen == null) return;
    // Passing through songs on the way to another is not listening.
    if (listen.time < const Duration(seconds: 1) && !listen.played) return;
    stats.save(listen);
  }

  void _setAnchor(Duration at, {required bool running}) {
    _anchor = at;
    _sinceAnchor.reset();
    running ? _sinceAnchor.start() : _sinceAnchor.stop();
  }

  void _onLibrary() {
    if (_restoring || !library.ready || library.scanning) return;
    final before = queue.items.length;
    queue.sync(library.latest, [
      for (final s in library.songs)
        if (!_known.contains(s.id)) s,
    ]);
    _known = {for (final s in library.songs) s.id};
    _moved = true;
    if (queue.items.length != before) _queueChanged();
    if (_loaded.isNotEmpty) _syncNext();
  }

  /// The outputs to choose from, besides the system's default.
  ValueListenable<List<AudioOutput>> get outputs => _engine.outputs;

  /// Applies [equalizer] without keeping it, while it is being adjusted.
  void previewEqualizer(Equalizer equalizer) =>
      _engine.setEqualizer(equalizer.applied);

  void _onSettings() {
    _engine
      ..fades = settings.fades
      ..setEqualizer(settings.equalizer.applied);
    _syncAnalysis();
    if (_loaded.isNotEmpty) {
      _syncEnd();
      _syncNext();
    }
    if (settings.output != _output) {
      _output = settings.output;
      _engine.setOutput(_output);
    }
    if (settings.replayGain == _replayGain) return;
    _replayGain = settings.replayGain;
    for (final song in {for (final l in _loaded.values) l.entry.song}) {
      _engine.setGain(song.path, song.loudness.factor(_replayGain));
    }
  }

  // --- Sleep timer -------------------------------------------------------

  DateTime? get sleepAt => _sleepAt;

  /// Whether the song playing when the time is up still ends.
  bool get sleepFinishesSong => _finishSong;
  set sleepFinishesSong(bool value) {
    _finishSong = value;
    notifyListeners();
  }

  /// Whether playback stops when the current song ends.
  bool get stopsAfterCurrent => _stopAfterCurrent;

  /// Stops after [delay], as [sleepFinishesSong] says.
  void sleepIn(Duration delay) {
    _clearSleep();
    _sleepAt = clock.now().add(delay);
    _sleep = Timer(delay, _fallAsleep);
    notifyListeners();
  }

  void sleepAfterCurrent() {
    _clearSleep();
    _stopAfterCurrent = true;
    _syncNext();
    notifyListeners();
  }

  void cancelSleep() {
    _clearSleep();
    _syncNext();
    notifyListeners();
  }

  void _clearSleep() {
    _sleep?.cancel();
    _sleep = null;
    _sleepAt = null;
    _stopAfterCurrent = false;
  }

  Future<void> _fallAsleep() async {
    _sleepAt = null;
    if (!playing) return notifyListeners();
    if (_finishSong) {
      _stopAfterCurrent = true;
      notifyListeners();
      return _syncNext();
    }
    notifyListeners();
    _playOn = false;
    _fading = true;
    await _engine.pause(fade: const Duration(seconds: 3));
    _fading = false;
  }

  // --- Session -----------------------------------------------------------

  Future<void> restore() async {
    final state = await _database
        .select(_database.playbackStates)
        .getSingleOrNull();
    final rows = await (_database.select(
      _database.queueSongs,
    )..orderBy([(s) => OrderingTerm(expression: s.playPosition)])).get();
    if (state == null || queue.items.isNotEmpty) return;
    _restoring = true;
    _known = {for (final s in library.songs) s.id};
    final kept = [
      for (final row in rows)
        if (library.byId(row.songId) case final song?) (row, song),
    ];
    // When the current song is gone, continue with the one after it.
    final index = kept
        .where((k) => k.$1.playPosition < state.playPosition)
        .length;
    queue
      ..repeat = state.repeat
      ..restore(
        [for (final (_, song) in kept) song],
        [for (final (row, _) in kept) row.originalPosition],
        index,
        shuffle: state.shuffle,
        isLibrary: state.isLibrary,
      );
    var position = Duration.zero;
    if (kept.any((k) => k.$1.playPosition == state.playPosition)) {
      position = Duration(milliseconds: state.elapsedMs);
    }
    if (song != null) await _load(play: false, position: position);
    _restoring = false;
    _onLibrary();
  }

  void _savePosition() {
    if (song == null || _restoring) return;
    _saveListen();
    _save();
  }

  Future<void> _save() {
    var (songs, originals) = _saved;
    var moved = false;
    if (_moved) {
      _moved = false;
      songs = [for (final e in queue.items) e.song.id];
      originals = queue.originalPositions;
      moved =
          !listEquals(songs, _saved.$1) || !listEquals(originals, _saved.$2);
      _saved = (songs, originals);
    }
    final state = PlaybackStateRow(
      id: 0,
      playPosition: queue.index,
      elapsedMs: position.inMilliseconds,
      shuffle: queue.shuffle,
      repeat: queue.repeat,
      isLibrary: queue.isLibrary,
    );
    return _database.write(() async {
      if (moved) {
        await _database.delete(_database.queueSongs).go();
        await _database.batch(
          (batch) => batch.insertAll(_database.queueSongs, [
            for (final (i, id) in songs.indexed)
              QueueSongRow(
                playPosition: i,
                originalPosition: originals[i],
                songId: id,
              ),
          ]),
        );
      }
      await _database
          .into(_database.playbackStates)
          .insertOnConflictUpdate(state);
    });
  }

  /// Saves whatever is pending, before the app may go away.
  Future<void> flush() async {
    _savePosition();
    await _saveQueue.flush();
    await _database.settled;
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    _engine.playing.removeListener(_onPlaying);
    library.removeListener(_onLibrary);
    settings.removeListener(_onSettings);
    _analyzer?.removeListener(_onAnalysis);
    _sleep?.cancel();
    _positionSaver?.cancel();
    super.dispose();
  }
}
