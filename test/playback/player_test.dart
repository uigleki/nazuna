import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/model/loudness.dart';
import 'package:nazuna/model/repeat_mode.dart';
import 'package:nazuna/model/song.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/playback/analyzer.dart';
import 'package:nazuna/playback/player.dart';
import 'package:path/path.dart' as p;

import '../support.dart';

void main() {
  late Directory temp;
  late Database database;
  late Library library;
  late Settings settings;

  /// The time of the players from [open], which only a test moves on.
  var now = DateTime(2026);

  setUp(() async {
    temp = temporaryFolder();
    final music = Directory(p.join(temp.path, 'music'))..createSync();
    for (final name in ['song.flac', 'song.mp3']) {
      File('test/fixtures/$name').copySync('${music.path}/$name');
    }
    File('${music.path}/plain.wav').writeAsBytesSync(_wav());
    database = memoryDatabase();
    library = Library(database, FolderSource(music.path));
    addTearDown(library.dispose);
    settings = Settings();
    await library.start();
  });

  (PlayerController, FakeEngine) open({PlayStats? stats, Analyzer? analyzer}) {
    final engine = FakeEngine();
    final player = PlayerController(
      engine: engine,
      analyzer: analyzer,
      library: library,
      settings: settings,
      stats: stats ?? PlayStats(database),
      database: database,
      stopwatch: Clock(() => now).stopwatch,
    );
    return (player, engine);
  }

  test('applies a new ReplayGain setting to the songs it holds', () async {
    settings.replayGain = const ReplayGain(mode: ReplayGainMode.track);
    final (player, engine) = open();
    final tagged = library.songs.where((s) => s.path.endsWith('.flac'));
    await player.playSongs([...tagged, ...library.songs]);
    expect(engine.current!.gain, closeTo(0.5, 0.001));
    settings.replayGain = const ReplayGain();
    expect(engine.gains[engine.current!.path], 1);
    expect(engine.gains[engine.next!.path], 1);
    await player.next();
    expect(engine.current!.gain, 1);
  });

  test('plays files another app opens, even ones not scanned yet', () async {
    final music = p.join(temp.path, 'music');
    TestWidgetsFlutterBinding.ensureInitialized();
    final platform = DesktopPlatform(settings, music);
    final (player, engine) = open();
    final problems = <String>[];
    player.problems.listen(problems.add);
    final flac = p.join(music, 'song.flac');
    final late = File(flac).copySync(p.join(music, 'late.flac')).path;
    platform.open([flac, late, p.join(temp.path, 'elsewhere.mp3')]);
    await player.open(await platform.opened.first);
    expect([for (final e in player.queue.items) e.song.path], [flac, late]);
    expect(engine.current!.path, flac);
    expect(player.playing, isTrue);
    expect(problems, ['elsewhere.mp3']);
  });

  test('plays an opened file outside the folders without listing it', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final platform = DesktopPlatform(settings, p.join(temp.path, 'music'));
    final (player, engine) = open();
    final problems = <String>[];
    player.problems.listen(problems.add);
    String outside(String from, String to) =>
        File('test/fixtures/$from').copySync(p.join(temp.path, to)).path;
    final before = [...library.songs];

    final song = outside('song.ogg', 'elsewhere.ogg');
    platform.open([song, outside('cover.png', 'cover.png')]);
    final opened = StreamIterator(platform.opened);
    await opened.moveNext();
    await player.open(opened.current);
    expect(player.song!.title, '夜明けの歌');
    expect(engine.current!.path, song);
    expect(problems, ['cover.png']);
    expect(library.songs, before);

    // The queue and the history hold it like any other
    await library.scanNow();
    expect(player.queue.items, hasLength(1));
    now = now.add(const Duration(seconds: 1));
    await player.playSongs([before.first]);
    await database.settled;
    final plays = await database.select(database.plays).get();
    expect(library.byId(plays.single.songId)?.path, song);

    // A copy of one in the library counts as that song
    final copy = File(before.first.path)
        .copySync(p.join(temp.path, 'copy${p.extension(before.first.path)}'));
    platform.open([copy.path]);
    await opened.moveNext();
    await player.open(opened.current);
    expect(player.song!.path, copy.path);
    expect(player.song!.id, before.first.id);

    // Moved into the folders, it plays on from there
    platform.open([song]);
    await opened.moveNext();
    await player.open(opened.current);
    final moved = p.join(temp.path, 'music', 'moved.ogg');
    File(song).renameSync(moved);
    await library.scanNow();
    expect(player.song!.path, moved);
    await opened.cancel();
  });

  group('the volume comes back', () {
    test('after a mute that outlasts the app', () async {
      final (player, _) = open();
      player
        ..setVolume(0.3)
        ..toggleMute();
      await settings.settled;
      final (again, engine) = await () async {
        settings = Settings();
        await settings.load();
        return open();
      }();
      expect(again.volume, 0);
      again.toggleMute();
      expect(again.volume, 0.3);
      expect(engine.volume, 0.3);
    });

    test('after it was dragged down to nothing', () {
      var time = DateTime(2026);
      withClock(Clock(() => time), () {
        final (player, _) = open();
        player.setVolume(0.6);
        time = time.add(const Duration(minutes: 1));
        for (final step in [0.5, 0.3, 0.1, 0.0]) {
          time = time.add(const Duration(milliseconds: 50));
          player.setVolume(step);
        }
        player.toggleMute();
        expect(player.volume, 0.6);
      });
    });

    test('quietly when nothing tells what it was', () {
      settings.volume = 0;
      final (player, _) = open();
      player.toggleMute();
      expect(player.volume, 0.5);
    });
  });

  test('finds an opened file behind a link', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final music = p.join(temp.path, 'music');
    final link = Link(p.join(temp.path, 'link'))..createSync(music);
    final platform = DesktopPlatform(settings, music)
      ..open([p.join(link.path, 'song.flac')]);
    final (player, engine) = open();
    await player.open(await platform.opened.first);
    expect(engine.current!.path, p.join(music, 'song.flac'));
  });

  test('a file found late does not replace a newer choice', () async {
    final (player, engine) = open();
    final late = File(library.songs.first.path)
        .copySync(p.join(temp.path, 'music', 'late.flac'))
        .path;
    final opening = player.open([
      (name: 'late', path: null, matches: (song) => song.path == late),
    ]);
    final chosen = library.songs.last;
    await player.playSongs([chosen]);
    await opening;
    expect(engine.current!.path, chosen.path);
    expect(library.byPath(late), isNotNull);
  });

  group('skipping silence', () {
    const start = Duration(milliseconds: 100);
    const end = Duration(milliseconds: 400);

    /// Each song, half a second long, is silent for its first and last tenth of a second.
    Future<void> decode(String path, String out) async => File(out)
        .writeAsBytesSync(
          pcm([(0.1, 0), (0.3, 0.5), (0.1, 0)]).buffer.asUint8List(),
        );

    late Analyzer analyzer;
    setUp(() {
      settings.skipSilence = true;
      analyzer = Analyzer('${temp.path}/analysis', decode: decode)
        ..onAnalyzed = library.setAnalyzed;
    });

    Future<void> analyzed(List<Song> songs) async {
      analyzer.want(songs);
      await until(() => songs.every((s) => analyzer.of(s) != null));
      await pumpEventQueue();
    }

    bool near(Duration? a, Duration b) =>
        a != null && (a - b).inMilliseconds.abs() <= 1;

    test('plays a song not yet analyzed at once, and trims its end '
        'when known', () async {
      final gate = Completer<void>();
      final slow = Analyzer(
        '${temp.path}/analysis',
        decode: (path, out) async {
          await gate.future;
          await decode(path, out);
        },
      );
      final (player, engine) = open(analyzer: slow);
      final [a, b, _] = library.songs;
      await player.playSongs([a, b]);
      expect(engine.current!.path, a.path);
      expect(player.playing, isTrue);
      expect(engine.loadedAt, Duration.zero);
      expect(engine.end, isNull);
      gate.complete();
      await until(() => engine.end != null);
      expect(near(engine.end, end), isTrue);
      await until(() => engine.next?.end != null);
      expect(near(engine.next!.start, start), isTrue);
      expect(near(engine.next!.end, end), isTrue);
      player.dispose();
    });

    test('gives the engine where the sound starts and ends', () async {
      final [a, b, _] = library.songs;
      await analyzed([a, b]);
      final (player, engine) = open(analyzer: analyzer);
      await player.playSongs([a, b]);
      expect(near(engine.loadedAt, start), isTrue);
      expect(near(engine.end, end), isTrue);
      expect(near(engine.next!.start, start), isTrue);
      expect(near(engine.next!.end, end), isTrue);
      engine.finish();
      await pumpEventQueue();
      expect(player.song, b);
      expect(player.position, greaterThanOrEqualTo(start));
      expect(near(engine.end, end), isTrue);

      settings.skipSilence = false;
      await pumpEventQueue();
      expect(engine.end, isNull);
      player.dispose();
    });

    test('opens a song analyzed before trimmed, after a restart', () async {
      final [a, _, _] = library.songs;
      await analyzed([a]);
      final (player, engine) = open(
        analyzer: Analyzer('${temp.path}/analysis', decode: decode),
      );
      await player.playSongs([a]);
      expect(near(engine.loadedAt, start), isTrue);
      expect(near(engine.end, end), isTrue);
      player.dispose();
    });

    test('holds seeks within the sound, and starts over at it', () async {
      final [a, b, _] = library.songs;
      await analyzed([a, b]);
      final (player, engine) = open(analyzer: analyzer);
      await player.playSongs([a, b]);
      await player.seek(const Duration(milliseconds: 50));
      expect(near(engine.seeks.last, start), isTrue);
      await player.seek(const Duration(milliseconds: 450));
      expect(engine.seeks.last, lessThan(end));
      expect(engine.seeks.last, greaterThanOrEqualTo(start));
      await player.previous();
      expect(near(engine.seeks.last, start), isTrue);
      player.dispose();
    });

    test('keeps a resumed position, even in the trimmed start', () async {
      final [a, b, _] = library.songs;
      await analyzed([a, b]);
      final (first, _) = open(analyzer: analyzer);
      await first.playSongs([a, b]);
      await first.pause();
      settings.skipSilence = false;
      await first.seek(const Duration(milliseconds: 50));
      settings.skipSilence = true;
      await first.flush();
      first.dispose();

      final (second, engine) = open(analyzer: analyzer);
      await second.restore();
      expect(engine.loadedAt, const Duration(milliseconds: 50));
      expect(near(engine.end, end), isTrue);
      second.dispose();
    });
  });

  test('keeps time at other speeds, and counts how much was heard', () async {
    final stats = PlayStats(database);
    final (player, engine) = open(stats: stats);
    final long = File(p.join(temp.path, 'music', 'long.wav'))
      ..writeAsBytesSync(_wav(seconds: 60));
    await library.scanNow();
    final song = library.byPath(long.path)!;
    await player.playSongs([song, ...library.songs.where((s) => s != song)]);
    now = now.add(const Duration(seconds: 10));
    player.speed = 2;
    expect(engine.speed, 2);
    expect(player.position, const Duration(seconds: 10));
    now = now.add(const Duration(seconds: 11));
    expect(player.position, const Duration(seconds: 32));
    player.speed = 0.5;
    now = now.add(const Duration(seconds: 2));
    expect(player.position, const Duration(seconds: 33));
    await player.pause();
    now = now.add(const Duration(seconds: 5));
    expect(player.position, const Duration(seconds: 33));
    await player.play();
    await player.next();
    expect(stats.of(song).plays, 1);
    expect(player.speed, 0.5);
    player.speed = 9;
    expect(player.speed, PlayerController.fastest);
  });

  test('counts songs heard to the middle, and those left early', () async {
    final stats = PlayStats(database);
    final (player, _) = open(stats: stats);
    final long = File(p.join(temp.path, 'music', 'long.wav'))
      ..writeAsBytesSync(_wav(seconds: 60));
    await library.scanNow();
    final b = library.byPath(long.path)!;
    final [a, c, ...] = library.songs.where((s) => s != b).toList();
    await player.playSongs([a, b, c]);
    now = now.add(a.duration ~/ 2);
    await player.next();
    expect(stats.of(a).plays, 1);
    expect(stats.of(a).skips, 0);

    now = now.add(const Duration(seconds: 1));
    await player.next();
    expect(stats.of(b).plays, 0);
    expect(stats.of(b).skips, 1);

    await player.pause();
    await player.previous();
    expect(stats.of(c).skips, 0, reason: 'never heard');
    expect(stats.recent(library.songs), [a]);
    await database.settled;
    final again = PlayStats(database);
    await again.load();
    expect(again.of(b).skips, 1);
    player.dispose();
  });

  test('keeps how long a song was heard and how it ended', () async {
    final (player, engine) = open();
    final [a, b, c] = library.songs;
    await player.playSongs([a, b, c]);
    now = now.add(const Duration(seconds: 1));
    engine.finish();
    now = now.add(const Duration(seconds: 1));
    await player.next();
    now = now.add(const Duration(seconds: 1));
    await player.pause();
    await player.flush();
    final plays = await database.select(database.plays).get();
    expect(
      [for (final p in plays) (p.songId, p.ending)],
      [
        (a.id, PlayEnding.finished),
        (b.id, PlayEnding.skipped),
        (c.id, PlayEnding.stopped),
      ],
    );
    expect(plays.every((p) => p.listenedMs >= 1000), isTrue);
    player.dispose();
  });

  test('restores the queue, the song, and the position, paused', () async {
    expect(library.songs, hasLength(3));
    final (first, _) = open();
    await first.playSongs(library.songs, start: 1, isLibrary: true);
    first
      ..shuffle = true
      ..repeat = RepeatMode.all;
    await first.pause();
    await first.seek(const Duration(milliseconds: 300));
    final order = [for (final e in first.queue.items) e.song.path];
    final original = first.queue.originalPositions;
    final playing = first.song!.path;
    await first.flush();
    first.dispose();

    final (second, engine) = open();
    await second.restore();
    expect([for (final e in second.queue.items) e.song.path], order);
    expect(second.queue.originalPositions, original);
    expect(second.song!.path, playing);
    expect(second.queue.shuffle, isTrue);
    expect(second.queue.repeat, RepeatMode.all);
    expect(second.playing, isFalse);
    expect(engine.loadedAt, const Duration(milliseconds: 300));
    second.dispose();
  });

  test('a seek, the next song, and a pause are saved at once', () async {
    final (player, engine) = open();
    Future<(int, int)> saved() async {
      await database.settled;
      final state = await database.select(database.playbackStates).getSingle();
      return (state.playPosition, state.elapsedMs);
    }

    await player.playSongs(library.songs);
    await player.seek(const Duration(milliseconds: 300));
    expect(await saved(), (0, 300));
    engine.finish();
    expect(await saved(), (1, 0));
    now = now.add(const Duration(milliseconds: 200));
    await player.pause();
    expect(await saved(), (1, 200));
    player.dispose();
  });

  test('keeps the next song loaded through queue changes', () async {
    final (player, engine) = open();
    final songs = library.songs;
    await player.playSongs(songs);
    expect(engine.next!.path, songs[1].path);
    await player.playNext([songs[2]]);
    expect(engine.next!.path, songs[2].path);
    engine.finish();
    await pumpEventQueue();
    expect(player.song, songs[2]);
    expect(engine.next!.path, songs[1].path);
    player.dispose();
  });

  test('only songs new to the library join its queue', () async {
    final (first, _) = open();
    await library.scanNow();
    await first.playSongs(library.songs, isLibrary: true);
    final removed = first.queue.items[2].song;
    first.removeFromQueue(2);
    await first.flush();
    first.dispose();

    final (player, _) = open();
    await player.restore();
    final music = p.join(temp.path, 'music');
    File('test/fixtures/song.ogg').copySync(p.join(music, 'new.ogg'));
    await library.scanNow();
    final paths = [for (final e in player.queue.items) e.song.path];
    expect(paths, hasLength(3));
    expect(paths, contains(p.join(music, 'new.ogg')));
    expect(paths, isNot(contains(removed.path)));
    player.dispose();
  });

  test('tells of new tags of the song playing', () async {
    final (player, _) = open();
    await library.scanNow();
    final song = library.songs.firstWhere((s) => s.path.endsWith('.mp3'));
    await player.playSongs([song]);
    var told = 0;
    player.addListener(() => told++);
    await library.scanNow();
    expect(told, 0, reason: 'nothing changed');

    final file = File(song.path);
    final bytes = await file.readAsBytes();
    // The first letter of the title, after the tag's header, the frame's, and what tells UTF-16
    bytes.setRange(23, 25, 'A\x00'.codeUnits);
    await file.writeAsBytes(bytes);
    await file.setLastModified(DateTime(2030));
    await library.scanNow();
    await pumpEventQueue();
    expect(player.song!.title, 'A${song.title.substring(1)}');
    expect(told, isPositive);
    player.dispose();
  });

  test('hands the engine the new path of a renamed next song', () async {
    final (player, engine) = open();
    await library.scanNow();
    await player.playSongs(library.songs);
    final next = File(engine.next!.path);
    final to = p.join(p.dirname(next.path), 'renamed${p.basename(next.path)}');
    next.renameSync(to);
    await library.scanNow();
    await pumpEventQueue();
    expect(engine.next!.path, to);
    player.dispose();
  });

  test('follows a seek made outside the app while paused', () async {
    final (player, _) = open();
    await player.playSongs(library.songs);
    await player.pause();
    final jumps = <Duration>[];
    player.jumps.listen(jumps.add);
    var told = 0;
    player
      ..addListener(() => told++)
      ..followSeek(const Duration(milliseconds: 400));
    await pumpEventQueue();
    expect(player.position, const Duration(milliseconds: 400));
    expect(jumps, [const Duration(milliseconds: 400)]);
    expect(told, 1);
    player.dispose();
  });

  test('a skip while the sleep timer fades out does not undo it', () async {
    final (player, engine) = open();
    await player.playSongs(library.songs);
    engine.faded = Completer();
    player.sleepIn(Duration.zero);
    await pumpEventQueue();
    expect(player.playing, isTrue);
    await player.next();
    expect(player.playing, isFalse);
    engine.faded!.complete();
    await pumpEventQueue();
    await player.play();
    await player.next();
    expect(player.playing, isTrue);
    player.dispose();
  });

  test('the sleep timer can let the song finish', () async {
    final (player, engine) = open();
    await player.playSongs(library.songs);
    player
      ..sleepIn(Duration.zero)
      ..sleepFinishesSong = true;
    await pumpEventQueue();
    expect(player.playing, isTrue);
    expect(player.stopsAfterCurrent, isTrue);
    expect(engine.next, isNull);
    engine.finish();
    await pumpEventQueue();
    expect(player.playing, isFalse);
    expect(player.song, library.songs[1]);
    player.dispose();
  });

  test('the sleep timer can stop after the song playing', () async {
    final (player, engine) = open();
    await player.playSongs(library.songs);
    player.sleepAfterCurrent();
    await pumpEventQueue();
    expect(player.sleepFinishesSong, isFalse);
    expect(engine.next, isNull);
    player.cancelSleep();
    await pumpEventQueue();
    expect(engine.next, isNotNull);
    player.sleepAfterCurrent();
    engine.finish();
    await pumpEventQueue();
    expect(player.playing, isFalse);
    expect(player.stopsAfterCurrent, isFalse);
    player.dispose();
  });

  test('a broken song does not start a paused player', () async {
    final (player, engine) = open();
    await player.playSongs(library.songs);
    await player.pause();
    await player.next();
    engine.fail();
    await pumpEventQueue();
    expect(player.song, library.songs[2]);
    expect(player.playing, isFalse);
    player.dispose();
  });

  test('a song skipped before it failed takes no other with it', () async {
    final (player, engine) = open();
    final problems = <String>[];
    player.problems.listen(problems.add);
    await player.playSongs(library.songs);
    await player.next();
    final broken = engine.current!.token;
    await player.next();
    engine.fail(token: broken);
    await pumpEventQueue();
    expect(player.song, library.songs[2]);
    expect(problems, isEmpty);
    player.dispose();
  });

  test('going back skips a broken song backwards', () async {
    final (player, engine) = open();
    await player.playSongs(library.songs, start: 2);
    await player.previous();
    engine.fail();
    await pumpEventQueue();
    expect(player.song, library.songs[0]);
    player.dispose();
  });

  test('a song gone back to goes on to the next when it breaks off', () async {
    final (player, engine) = open();
    await player.playSongs(library.songs, start: 2);
    await player.previous();
    engine.fail(started: true);
    await pumpEventQueue();
    expect(player.song, library.songs[2]);
    player.dispose();
  });

  test('going back over nothing but broken songs returns', () async {
    final (player, engine) = open();
    await player.playSongs(library.songs, start: 2);
    await player.previous();
    for (var i = 0; i < 3; i++) {
      engine.fail();
      await pumpEventQueue();
    }
    expect(player.song, library.songs[2]);
    expect(player.playing, isTrue);
    player.dispose();
  });

  test('skips broken songs but not forever', () async {
    final (player, engine) = open();
    await player.playSongs(library.songs);
    player.repeat = RepeatMode.all;
    for (var i = 0; i < 3; i++) {
      engine.fail();
      await pumpEventQueue();
    }
    expect(player.playing, isFalse);
    player.dispose();
  });
}

/// Silence.
List<int> _wav({int seconds = 1}) {
  final bytes = 8000 * 2 * seconds;
  List<int> le(int v, int n) => [for (var i = 0; i < n; i++) v >> 8 * i & 255];
  return [
    ...'RIFF'.codeUnits, ...le(36 + bytes, 4), ...'WAVEfmt '.codeUnits, //
    ...le(16, 4), ...le(1, 2), ...le(1, 2), ...le(8000, 4), ...le(16000, 4),
    ...le(2, 2), ...le(16, 2), ...'data'.codeUnits, ...le(bytes, 4),
    ...List.filled(bytes, 0),
  ];
}
