import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/cache.dart';
import 'package:nazuna/library/analysis.dart';
import 'package:nazuna/library/song.dart';
import 'package:nazuna/playback/analyzer.dart';
import 'package:path/path.dart' as p;

import '../support.dart';

void main() {
  test('finds the sound at the outer edges only, keeping a gap', () {
    final sound = soundIn(pcm([(1, 0), (2, 0.5), (5, 0), (2, 0.5), (1, 0)]));
    expect(sound.start.inMilliseconds, closeTo(1000, 1));
    expect(sound.end!.inMilliseconds, closeTo(10000, 1));
  });

  test('draws a song even in loudness as tall bars', () {
    final analysis = analyze(pcm([(1, 0.5)]));
    expect(analysis.levels.reduce(math.min), greaterThan(0.9));
  });

  test('leaves sound that runs to the edges of the file untrimmed', () {
    expect(soundIn(pcm([(1, 0.5)])), (start: Duration.zero, end: null));
  });

  test('leaves a silent file untrimmed', () {
    const whole = (start: Duration.zero, end: null);
    expect(soundIn(pcm([(3, 0)])), whole);
    expect(soundIn(pcm([(3, 0.0005)])), whole);
  });

  test('makes the slices of a loud passage louder than a quiet one', () {
    final analysis = analyze(pcm([(5, 0.5), (5, 0.03)]));
    final loudness = analysis.loudness;
    final half = analysis.slices ~/ 2;
    double mean(Iterable<double> values) =>
        values.reduce((a, b) => a + b) / values.length;
    final loud = mean(loudness.take(half - 2));
    final quiet = mean(loudness.skip(half + 2));
    expect(loud, greaterThan(quiet + 20));
    expect(analysis.slices, 1000);
  });

  test('spreads the levels of a compressed song over the full height', () {
    final analysis = analyze(
      pcm([(1, 0), (4, 0.5), (4, 0.2), (4, 0.5), (1, 0)]),
    );
    double mean(int from, int to) =>
        analysis.levels.sublist(from, to).reduce((a, b) => a + b) / (to - from);
    final n = analysis.slices;
    final loud = mean(n * 2 ~/ 14, n * 4 ~/ 14);
    final quieter = mean(n * 6 ~/ 14, n * 8 ~/ 14);
    expect(loud, greaterThan(0.9));
    expect(quieter, lessThan(0.1));
    expect(analysis.levels.first, 0);
  });

  test('colors low sound red and high sound blue', () {
    Int16List tone(int hertz) => Int16List.fromList([
      for (var i = 0; i < 2 * Analysis.rate; i++)
        (math.sin(2 * math.pi * hertz * i / Analysis.rate) * 16000).round(),
    ]);
    final mood = analyze(Int16List.fromList([...tone(100), ...tone(17000)]))
        .mood;
    final last = mood.length ~/ 3 - 1;
    (double, double) redAndBlue(int slice) =>
        (mood[3 * slice], mood[3 * slice + 2]);
    final (lowRed, lowBlue) = redAndBlue(last ~/ 4);
    final (highRed, highBlue) = redAndBlue(last * 3 ~/ 4);
    expect(lowRed, greaterThan(lowBlue + 0.5));
    expect(highBlue, greaterThan(highRed + 0.5));
  });

  test('keeps an analysis as it was', () {
    final analysis = analyze(pcm([(1, 0), (1, 0.5)]));
    final back = Analysis.decode(analysis.encode())!;
    expect(back.bands, analysis.bands);
    expect(Analysis.decode(Uint8List(1)), isNull);
  });

  test('a full cache loses what was used longest ago', () async {
    final temp = Directory.systemTemp.createTempSync('nazuna');
    addTearDown(() => temp.deleteSync(recursive: true));
    File file(String name) => File('${temp.path}/$name');
    for (final (i, name) in ['a.png', 'b.png', 'c.png', 'half.part'].indexed) {
      file(name)
        ..writeAsBytesSync(Uint8List(10))
        ..setLastModifiedSync(DateTime(2026, 1, 1 + i));
    }
    await markUsed(file('a.png'));
    await trimCache(
      temp.path,
      names: {'a', 'b', 'c'},
      extension: '.png',
      limit: 20,
    );
    expect(temp.listSync().map((f) => p.basename(f.path)).toSet(), {
      'a.png',
      'c.png',
    });
    await trimCache(
      '${temp.path}/none',
      names: {},
      extension: '.png',
      limit: 20,
    );
  });

  test('a cache loses at once what no song needs', () async {
    final temp = Directory.systemTemp.createTempSync('nazuna');
    addTearDown(() => temp.deleteSync(recursive: true));
    for (final name in ['kept', 'orphan', 'new']) {
      File('${temp.path}/$name.png')
        ..writeAsBytesSync(Uint8List(10))
        ..setLastModifiedSync(
          name == 'new'
              ? DateTime.now().add(const Duration(minutes: 1))
              : DateTime(2026),
        );
    }
    await trimCache(temp.path, names: {'kept'}, extension: '.png', limit: 1000);
    expect(temp.listSync().map((f) => p.basename(f.path)).toSet(), {
      'kept.png',
      'new.png',
    });
  });

  group('Analyzer', () {
    late Directory temp;
    late File file;
    late Song one;
    var decodes = 0;

    Song track(String name, String path) =>
        song(name, path: path, duration: const Duration(seconds: 2));

    Future<void> decode(String path, String out) async {
      decodes++;
      File(out).writeAsBytesSync(pcm([(1, 0), (1, 0.5)]).buffer.asUint8List());
    }

    setUp(() {
      temp = Directory.systemTemp.createTempSync('nazuna');
      file = File('${temp.path}/a.flac')..writeAsStringSync('a');
      one = track('a', file.path);
      decodes = 0;
    });
    tearDown(() => temp.deleteSync(recursive: true));

    Future<Analysis?> wait(Analyzer analyzer, Song song) async {
      analyzer.want([song]);
      await until(() => analyzer.of(song) != null);
      return analyzer.of(song);
    }

    test('serves the same audio from the cache, wherever it is', () async {
      final first = Analyzer('${temp.path}/cache', decode: decode);
      Sound? sound;
      first.onAnalyzed = (_, found, _) => sound = found;
      final analysis = await wait(first, one);
      expect(sound!.start.inMilliseconds, 1000);
      expect(decodes, 1);
      expect(Directory('${temp.path}/cache').listSync(), hasLength(1));

      final second = Analyzer('${temp.path}/cache', decode: decode);
      expect((await wait(second, one))!.bands, analysis!.bands);
      expect(decodes, 1);

      final moved = file.renameSync('${temp.path}/b.flac').path;
      final third = Analyzer('${temp.path}/cache', decode: decode);
      await wait(third, track('a', moved));
      expect(decodes, 1);
      await wait(third, track('b', moved));
      expect(decodes, 2);
    });

    test('waits for a file that is away', () async {
      final analyzer = Analyzer('${temp.path}/cache', decode: decode);
      final away = track('b', '${temp.path}/away/a.flac');
      analyzer.want([away, one]);
      await until(() => analyzer.of(one) != null);
      expect(analyzer.of(away), isNull);
      file.copySync((File(away.path)..createSync(recursive: true)).path);
      expect(await wait(analyzer, away), isNotNull);
    });

    test('keeps nothing of a FLAC file still being copied', () async {
      final analyzer = Analyzer('${temp.path}/cache', decode: decode);
      final sounds = <Song>[];
      analyzer.onAnalyzed = (song, _, _) => sounds.add(song);
      final long = song('a', path: file.path);
      analyzer.want([long]);
      await until(() => decodes == 1);
      // Nothing tells that it gave up, but the next one waits for it.
      final other = file.copySync('${temp.path}/b.flac');
      await wait(analyzer, track('b', other.path));
      expect(analyzer.of(long), isNull);
      expect(sounds.map((s) => s.audioId), ['b']);
      expect(Directory('${temp.path}/cache').listSync(), hasLength(1));
      analyzer.want([long]);
      await pumpEventQueue();
      expect(decodes, 2, reason: 'not again until the file changes');
    });

    test('decodes again for the sound a cached analysis lacks', () async {
      await wait(Analyzer('${temp.path}/cache', decode: decode), one);
      var known = false;
      var told = false;
      final again = Analyzer('${temp.path}/cache', decode: decode)
        ..needsSound = ((_) => !known)
        ..onAnalyzed = ((_, _, _) => known = true)
        ..addListener(() => told = true);
      again.want([one]);
      await until(() => told);
      expect(known, isTrue);
      expect(decodes, 2);
    });

    test('analyzes again a file kept by an older version', () async {
      await wait(Analyzer('${temp.path}/cache', decode: decode), one);
      final cached = Directory('${temp.path}/cache').listSync().single as File;
      final old = cached.readAsBytesSync()..[3] = 0;
      cached.writeAsBytesSync(old);

      final again = Analyzer('${temp.path}/cache', decode: decode);
      expect(await wait(again, one), isNotNull);
      expect(decodes, 2);
    });

    test('does not retry a file it could not analyze', () async {
      Future<void> broken(String path, String out) async {
        decodes++;
        throw const FileSystemException('broken');
      }

      for (var i = 0; i < 2; i++) {
        final analyzer = Analyzer('${temp.path}/cache', decode: broken);
        var told = false;
        analyzer
          ..addListener(() => told = true)
          ..want([one]);
        await until(() => told);
        expect(analyzer.of(one), isNull);
      }
      expect(decodes, 1);
    });
  });
}

(Analysis, Sound, Duration) _finish(Int16List samples) =>
    (AnalysisBuilder(samples.length)..add(samples)).finish();

Analysis analyze(Int16List samples) => _finish(samples).$1;

Sound soundIn(Int16List samples) => _finish(samples).$2;
