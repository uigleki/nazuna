import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/model/equalizer.dart';
import 'package:nazuna/model/loudness.dart';
import 'package:nazuna/model/repeat_mode.dart';
import 'package:nazuna/model/song.dart';
import 'package:nazuna/playback/analyzer.dart';
import 'package:nazuna/playback/player.dart';
import 'package:path/path.dart' as p;

import '../support/data.dart';
import '../support/fakes.dart';
import '../support/songs.dart';

void main() {
  late Database database;
  late Library library;
  late Settings settings;
  late PlayStats stats;
  late FakeEngine engine;
  late DateTime now;

  /// Three songs of three minutes, in the order of the library.
  late Song a, b, c;

  setUp(() async {
    database = memoryDatabase();
    settings = Settings();
    stats = PlayStats(database);
    now = DateTime(2026);
    library = await libraryOf(database, [song('a'), song('b'), song('c')]);
    [a, b, c] = library.songs;
  });

  /// A player with an engine of its own, whose time only [pass] moves on.
  PlayerController open({Analyzer? analyzer}) {
    final player = PlayerController(
      engine: engine = FakeEngine(),
      analyzer: analyzer,
      library: library,
      settings: settings,
      stats: stats,
      database: database,
      stopwatch: Clock(() => now).stopwatch,
    );
    addTearDown(player.dispose);
    return player;
  }

  void pass(Duration time) => now = now.add(time);

  /// The player of the next run of the app, which is paused where [player] is.
  Future<PlayerController> restarted(
    PlayerController player, {
    Analyzer? analyzer,
  }) async {
    await player.pause();
    await player.flush();
    final next = open(analyzer: analyzer);
    await next.restore();
    return next;
  }

  List<Song> queued(PlayerController player) => [
    for (final entry in player.queue.items) entry.song,
  ];

  group('the position', () {
    test('goes on between the reports of the engine', () async {
      final player = open();
      await player.playSongs([a]);
      pass(const Duration(seconds: 10));
      expect(player.position, const Duration(seconds: 10));
    });

    test('stands still while paused', () async {
      final player = open();
      await player.playSongs([a]);
      pass(const Duration(seconds: 10));
      await player.pause();
      pass(const Duration(seconds: 5));
      expect(player.position, const Duration(seconds: 10));
    });

    test('goes on at the new speed from where it is', () async {
      final player = open();
      await player.playSongs([a]);
      pass(const Duration(seconds: 10));
      player.speed = 2;
      expect(player.position, const Duration(seconds: 10));
      pass(const Duration(seconds: 10));
      expect(player.position, const Duration(seconds: 30));
    });

    test('follows a seek made outside the app', () async {
      final player = open();
      await player.playSongs([a]);
      await player.pause();
      const to = Duration(seconds: 40);
      unawaited(expectLater(player.jumps, emits(to)));
      player.followSeek(to);
      expect(player.position, to);
    });

    test('never passes the end of the song', () async {
      final player = open();
      await player.playSongs([a]);
      await player.seek(a.duration * 2);
      expect(player.position, a.duration);
    });
  });

  group('going back', () {
    test('goes to the song before when this one only just started', () async {
      final player = open();
      await player.playSongs([a, b], start: 1);
      pass(const Duration(seconds: 2));
      await player.previous();
      expect(player.song, a);
    });

    test('starts the song over later in it', () async {
      final player = open();
      await player.playSongs([a, b], start: 1);
      pass(const Duration(seconds: 10));
      await player.previous();
      expect(player.song, b);
      expect(engine.seeks, [Duration.zero]);
    });
  });

  group('the speed', () {
    test('reaches the engine', () {
      open().speed = 1.5;
      expect(engine.speed, 1.5);
    });

    test('stays for the next song', () async {
      final player = open();
      await player.playSongs([a, b]);
      player.speed = 0.5;
      await player.next();
      expect(player.speed, 0.5);
    });

    test('has a limit', () {
      final player = open()..speed = 9;
      expect(player.speed, PlayerController.fastest);
    });
  });

  group('the next song', () {
    test('is loaded ahead', () async {
      await open().playSongs([a, b]);
      expect(engine.next!.path, b.path);
    });

    test('follows a change of the queue', () async {
      final player = open();
      await player.playSongs([a, b, c]);
      await player.playNext([c]);
      expect(engine.next!.path, c.path);
    });

    test('makes way for the one after it once it plays', () async {
      final player = open();
      await player.playSongs([a, b, c]);
      engine.finish();
      expect(player.song, b);
      expect(engine.next!.path, c.path);
    });
  });

  test('ReplayGain set anew applies to the songs already loaded', () async {
    library = await libraryOf(memoryDatabase(), [
      for (final name in ['a', 'b'])
        song(name, loudness: const Loudness(trackGain: -6.0206)),
    ]);
    settings.replayGain = const ReplayGain(mode: ReplayGainMode.track);
    await open().playSongs(library.songs);
    expect(engine.current!.gain, closeTo(0.5, 0.001));
    settings.replayGain = const ReplayGain();
    expect(engine.gains, {engine.current!.path: 1, engine.next!.path: 1});
  });

  test('an equalizer being adjusted is heard without being kept', () {
    final bass = Equalizer(on: true, gains: EqualizerPreset.bass.gains);
    open().previewEqualizer(bass);
    expect(engine.equalizer, bass.gains);
    expect(settings.equalizer, isNot(bass));
  });

  group('the volume comes back', () {
    test('after a mute that outlasts the app', () async {
      open()
        ..setVolume(0.3)
        ..toggleMute();
      await settings.settled;
      settings = Settings();
      await settings.load();
      final again = open();
      expect(engine.volume, 0);
      again.toggleMute();
      expect(engine.volume, 0.3);
    });

    test('after it was dragged down to nothing', () {
      withClock(Clock(() => now), () {
        final player = open()..setVolume(0.6);
        pass(const Duration(minutes: 1));
        for (final step in [0.5, 0.3, 0.1, 0.0]) {
          pass(const Duration(milliseconds: 50));
          player.setVolume(step);
        }
        player.toggleMute();
        expect(player.volume, 0.6);
      });
    });

    test('quietly when nothing tells what it was', () {
      settings.volume = 0;
      final player = open()..toggleMute();
      expect(player.volume, 0.5);
    });
  });

  group('files another app opens', () {
    OpenedFile file(String name, {Song? song}) =>
        (name: name, path: null, matches: (s) => s.id == song?.id);

    test('play in place of the queue', () async {
      final player = open();
      await player.playSongs([c]);
      await player.open([file('a', song: a), file('b', song: b)]);
      expect(queued(player), [a, b]);
      expect(engine.current!.path, a.path);
      expect(player.playing, isTrue);
    });

    test('are named when they can not be played', () async {
      final player = open();
      unawaited(expectLater(player.problems, emits('gone.mp3')));
      await player.open([file('a', song: a), file('gone.mp3')]);
      expect(queued(player), [a]);
    });

    test('do not replace what was chosen while they were looked for', () async {
      final player = open();
      final opening = player.open([file('a', song: a)]);
      await player.playSongs([b]);
      await opening;
      expect(player.song, b);
    });
  });

  group('skipping silence', () {
    // Each song is a second long in its file, of which the middle has sound
    const start = Duration(milliseconds: 200);
    const end = Duration(milliseconds: 800);
    late String cache;

    setUp(() {
      settings.skipSilence = true;
      cache = '${temporaryFolder().path}/analysis';
    });

    Future<void> decode(String path, String out) async => File(out)
        .writeAsBytesSync(
          pcm([(0.2, 0), (0.6, 0.5), (0.2, 0)]).buffer.asUint8List(),
        );

    /// Has the library know where the sound of [songs] is.
    void analyzed(List<Song> songs) {
      for (final song in songs) {
        library.setAnalyzed(song, (start: start, end: end), song.duration);
      }
    }

    test('plays only the sound of a song', () async {
      analyzed([a]);
      await open().playSongs([a]);
      expect(engine.loadedAt, start);
      expect(engine.end, end);
    });

    test('plays only the sound of the next song', () async {
      analyzed([b]);
      await open().playSongs([a, b]);
      expect(engine.next!.start, start);
      expect(engine.next!.end, end);
    });

    test('plays a song not analyzed yet at once, as it is', () async {
      final player = open();
      await player.playSongs([a]);
      expect(player.playing, isTrue);
      expect(engine.loadedAt, Duration.zero);
      expect(engine.end, isNull);
    });

    test(
      'trims the song playing and the next once they are analyzed',
      () async {
        final folder = temporaryFolder().path;
        library = await scanned(memoryDatabase(), folder);
        for (final name in ['song.flac', 'song.mp3']) {
          copyFixture(name, p.join(folder, name));
        }
        await library.scanNow();
        final known = Completer<void>();
        final player = open(
          analyzer: Analyzer(
            cache,
            decode: (path, out) async {
              await known.future;
              await decode(path, out);
            },
          ),
        );
        await player.playSongs(library.songs);
        expect(engine.end, isNull);

        known.complete();
        await until(() => engine.end != null && engine.next?.end != null);
        expect(engine.end, about(end));
        expect(engine.next!.start, about(start));
        expect(engine.next!.end, about(end));
      },
    );

    test('plays to the end once it is turned off', () async {
      analyzed([a]);
      await open().playSongs([a]);
      settings.skipSilence = false;
      expect(engine.end, isNull);
    });

    test('holds seeks within the sound', () async {
      analyzed([a]);
      final player = open();
      await player.playSongs([a]);
      await player.seek(Duration.zero);
      expect(engine.seeks.last, start);
      await player.seek(a.duration);
      expect(
        engine.seeks.last,
        allOf(greaterThanOrEqualTo(start), lessThan(end)),
      );
    });

    test('starts a song over where its sound starts', () async {
      analyzed([a]);
      final player = open();
      await player.playSongs([a]);
      await player.previous();
      expect(engine.seeks, [start]);
    });

    test('resumes even where it is silent', () async {
      final player = open();
      await player.playSongs([a]);
      await player.seek(const Duration(milliseconds: 50));
      analyzed([a]);
      await restarted(player);
      expect(engine.loadedAt, const Duration(milliseconds: 50));
      expect(engine.end, end);
    });
  });

  group('listening', () {
    test('to half of a song counts as a play', () async {
      final player = open();
      await player.playSongs([a, b]);
      pass(a.duration ~/ 2);
      await player.next();
      expect((stats.of(a).plays, stats.of(a).skips), (1, 0));
    });

    test('to less of it before the next counts as a skip', () async {
      final player = open();
      await player.playSongs([a, b]);
      pass(const Duration(seconds: 1));
      await player.next();
      expect((stats.of(a).plays, stats.of(a).skips), (0, 1));
    });

    test('counts nothing for a song only passed through', () async {
      final player = open();
      await player.playSongs([a, b]);
      await player.next();
      expect((stats.of(a).plays, stats.of(a).skips), (0, 0));
    });

    test('at double speed hears half of a song in a quarter of it', () async {
      final player = open();
      await player.playSongs([a, b]);
      player.speed = 2;
      pass(a.duration ~/ 4);
      await player.next();
      expect(stats.of(a).plays, 1);
    });

    test('is kept with its length and how it ended', () async {
      final player = open();
      await player.playSongs([a, b, c]);
      pass(const Duration(seconds: 1));
      engine.finish();
      pass(const Duration(seconds: 2));
      await player.next();
      pass(const Duration(seconds: 3));
      await player.pause();
      await player.flush();
      final plays = await database.select(database.plays).get();
      expect(
        [for (final p in plays) (p.songId, p.listenedMs, p.ending)],
        [
          (a.id, 1000, PlayEnding.finished),
          (b.id, 2000, PlayEnding.skipped),
          (c.id, 3000, PlayEnding.stopped),
        ],
      );
    });
  });

  group('after a restart', () {
    test('the song waits paused where it was', () async {
      final player = open();
      await player.playSongs([a, b], start: 1);
      await player.seek(const Duration(seconds: 30));
      final next = await restarted(player);
      expect(next.song, b);
      expect(engine.loadedAt, const Duration(seconds: 30));
      expect(next.playing, isFalse);
    });

    test('a shuffled queue keeps its order, and the one before', () async {
      final player = open();
      await player.playSongs([a, b, c], shuffle: true);
      player.repeat = RepeatMode.all;
      final order = queued(player);
      final next = await restarted(player);
      expect(queued(next), order);
      expect(next.queue.repeat, RepeatMode.all);
      next.shuffle = false;
      expect(queued(next), [a, b, c]);
    });
  });

  group('the place in the queue is saved at once', () {
    Future<(int, int)> saved() async {
      await database.settled;
      final state = await database.select(database.playbackStates).getSingle();
      return (state.playPosition, state.elapsedMs);
    }

    test('on a seek', () async {
      final player = open();
      await player.playSongs([a, b]);
      await player.seek(const Duration(seconds: 30));
      expect(await saved(), (0, 30000));
    });

    test('on the next song', () async {
      await open().playSongs([a, b]);
      engine.finish();
      expect(await saved(), (1, 0));
    });

    test('on a pause', () async {
      final player = open();
      await player.playSongs([a, b]);
      pass(const Duration(seconds: 2));
      await player.pause();
      expect(await saved(), (0, 2000));
    });
  });

  group('once its files change', () {
    late String music;

    setUp(() async {
      music = temporaryFolder().path;
      for (final name in ['song.flac', 'song.mp3', 'song.wav']) {
        copyFixture(name, p.join(music, name));
      }
      database = memoryDatabase();
      library = await scanned(database, music);
    });

    String name(Song song) => p.basename(song.path);

    test('the library gives its queue only the songs new to it', () async {
      final player = open();
      await player.playSongs(library.songs, isLibrary: true);
      player.removeFromQueue(
        player.queue.items.indexWhere((e) => name(e.song) == 'song.wav'),
      );
      final next = await restarted(player);
      copyFixture('song.ogg', p.join(music, 'new.ogg'));
      await library.scanNow();
      expect(
        queued(next).map(name),
        unorderedEquals(['song.flac', 'song.mp3', 'new.ogg']),
      );
    });

    test('new tags of the song playing show', () async {
      final player = open();
      final flac = library.byPath(p.join(music, 'song.flac'))!;
      await player.playSongs([flac]);
      var told = 0;
      player.addListener(() => told++);
      await library.scanNow();
      expect(told, 0, reason: 'nothing changed');

      final file = File(flac.path);
      final bytes = file.readAsBytesSync();
      final title = 'TITLE='.codeUnits;
      final at = Iterable<int>.generate(bytes.length).firstWhere(
        (i) =>
            Iterable<int>.generate(title.length)
                .every((j) => bytes[i + j] == title[j]),
      );
      // One character of three bytes for another
      bytes.setRange(at + 6, at + 9, const [0xE6, 0x98, 0xBC]);
      file
        ..writeAsBytesSync(bytes)
        ..setLastModifiedSync(DateTime(2030));
      await library.scanNow();
      expect(player.song!.title, '昼明けの歌');
      expect(told, isPositive);
    });

    test('the next song is played from its new path', () async {
      await open().playSongs(library.songs);
      final to = p.join(music, 'renamed${p.extension(engine.next!.path)}');
      File(engine.next!.path).renameSync(to);
      await library.scanNow();
      expect(engine.next!.path, to);
    });
  });

  group('the sleep timer', () {
    test('fades out', () async {
      final player = open();
      await player.playSongs([a]);
      player.sleepIn(Duration.zero);
      await pumpEventQueue();
      expect(player.playing, isFalse);
      expect(player.song, a);
    });

    test('is not undone by a skip while it fades', () async {
      final player = open();
      await player.playSongs([a, b, c]);
      engine.faded = Completer();
      player.sleepIn(Duration.zero);
      await pumpEventQueue();
      await player.next();
      expect(player.playing, isFalse);
    });

    test('leaves skips as they were once it is over', () async {
      final player = open();
      await player.playSongs([a, b, c]);
      player.sleepIn(Duration.zero);
      await pumpEventQueue();
      await player.play();
      await player.next();
      expect(player.playing, isTrue);
    });

    test('can let the song finish', () async {
      final player = open();
      await player.playSongs([a, b]);
      player
        ..sleepIn(Duration.zero)
        ..sleepFinishesSong = true;
      await pumpEventQueue();
      expect(player.playing, isTrue);
      engine.finish();
      await pumpEventQueue();
      expect(player.playing, isFalse);
      expect(player.song, b);
    });

    test('can stop after the song playing, whenever that is', () async {
      final player = open();
      await player.playSongs([a, b]);
      player.sleepAfterCurrent();
      await pumpEventQueue();
      engine.finish();
      await pumpEventQueue();
      expect(player.playing, isFalse);
      expect(player.stopsAfterCurrent, isFalse);
    });

    test('lets the next song play once it is cancelled', () async {
      final player = open();
      await player.playSongs([a, b]);
      player
        ..sleepAfterCurrent()
        ..cancelSleep();
      await pumpEventQueue();
      engine.finish();
      expect(player.song, b);
      expect(player.playing, isTrue);
    });
  });

  group('a broken song', () {
    /// Has the song playing fail before it starts.
    Future<void> fail({int times = 1}) async {
      for (var i = 0; i < times; i++) {
        engine.fail();
        await pumpEventQueue();
      }
    }

    test('is named and skipped', () async {
      final player = open();
      unawaited(expectLater(player.problems, emits('a')));
      await player.playSongs([a, b]);
      await fail();
      expect(player.song, b);
      expect(player.playing, isTrue);
    });

    test('does not start a paused player', () async {
      final player = open();
      await player.playSongs([a, b, c]);
      await player.pause();
      await player.next();
      await fail();
      expect(player.song, c);
      expect(player.playing, isFalse);
    });

    test('skipped before it failed takes no other with it', () async {
      final player = open();
      final problems = <String>[];
      player.problems.listen(problems.add);
      await player.playSongs([a, b]);
      final broken = engine.current!.token;
      await player.next();
      engine.fail(token: broken);
      await pumpEventQueue();
      expect(player.song, b);
      expect(problems, isEmpty);
    });

    test('is skipped backwards on the way back', () async {
      final player = open();
      await player.playSongs([a, b, c], start: 2);
      await player.previous();
      await fail();
      expect(player.song, a);
    });

    test('gone back to leads to the next when it breaks off', () async {
      final player = open();
      await player.playSongs([a, b, c], start: 2);
      await player.previous();
      engine.fail(started: true);
      await pumpEventQueue();
      expect(player.song, c);
    });

    test('like all before it leads back to where the user was', () async {
      final player = open();
      await player.playSongs([a, b, c], start: 2);
      await player.previous();
      await fail(times: 3);
      expect(player.song, c);
      expect(player.playing, isTrue);
    });

    test('like all others stops a repeating queue', () async {
      final player = open();
      await player.playSongs([a, b, c]);
      player.repeat = RepeatMode.all;
      await fail(times: 3);
      expect(player.playing, isFalse);
    });
  });
}
