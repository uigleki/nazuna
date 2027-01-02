import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/analysis.dart';

import '../support/data.dart';
import '../support/songs.dart';

(Analysis, Sound, Duration) _finish(Int16List samples) =>
    (AnalysisBuilder(samples.length)..add(samples)).finish();

Analysis _analyze(Int16List samples) => _finish(samples).$1;

Sound _soundIn(Int16List samples) => _finish(samples).$2;

double _mean(Iterable<double> values) =>
    values.reduce((a, b) => a + b) / values.length;

void main() {
  group('the sound of a song', () {
    const whole = (start: Duration.zero, end: null);

    test('is found at the outer edges only, keeping a gap', () {
      final (:start, :end) = _soundIn(
        pcm([(1, 0), (2, 0.5), (5, 0), (2, 0.5), (1, 0)]),
      );
      expect(start, about(const Duration(seconds: 1)));
      expect(end, about(const Duration(seconds: 10)));
    });

    test('is the whole file when it runs to its edges', () {
      expect(_soundIn(pcm([(1, 0.5)])), whole);
    });

    test('is the whole file when that is silent', () {
      expect(_soundIn(pcm([(3, 0)])), whole);
    });

    test('is the whole file when that holds only noise', () {
      expect(_soundIn(pcm([(3, 0.0005)])), whole);
    });
  });

  test('a loud passage is louder than a quiet one', () {
    final analysis = _analyze(pcm([(5, 0.5), (5, 0.03)]));
    final half = analysis.slices ~/ 2;
    final loud = _mean(analysis.loudness.take(half - 2));
    final quiet = _mean(analysis.loudness.skip(half + 2));
    expect(loud, greaterThan(quiet + 20));
  });

  group('the bars', () {
    test('of a song even in loudness are all tall', () {
      final analysis = _analyze(pcm([(1, 0.5)]));
      expect(analysis.levels, everyElement(greaterThan(0.9)));
    });

    test('of a compressed song use the full height', () {
      final levels = _analyze(
        pcm([(1, 0), (4, 0.5), (4, 0.2), (4, 0.5), (1, 0)]),
      ).levels;
      double mean(int from, int to) => _mean(
        levels.sublist(levels.length * from ~/ 14, levels.length * to ~/ 14),
      );
      expect(mean(2, 4), greaterThan(0.9), reason: 'the louder passage');
      expect(mean(6, 8), lessThan(0.1), reason: 'the quieter passage');
      expect(levels.first, 0, reason: 'silence');
    });
  });

  test('low sound is red and high sound blue', () {
    List<int> tone(int hertz) => [
      for (var i = 0; i < 2 * Analysis.rate; i++)
        (math.sin(2 * math.pi * hertz * i / Analysis.rate) * 16000).round(),
    ];
    final mood = _analyze(Int16List.fromList([...tone(100), ...tone(17000)]))
        .mood;
    final slices = mood.length ~/ 3;
    (double, double) redAndBlue(int slice) =>
        (mood[3 * slice], mood[3 * slice + 2]);
    final (lowRed, lowBlue) = redAndBlue(slices ~/ 4);
    final (highRed, highBlue) = redAndBlue(slices * 3 ~/ 4);
    expect(lowRed, greaterThan(lowBlue + 0.5));
    expect(highBlue, greaterThan(highRed + 0.5));
  });

  group('the file of an analysis', () {
    test('brings it back', () {
      final analysis = _analyze(pcm([(1, 0), (1, 0.5)]));
      expect(Analysis.decode(analysis.encode())!.bands, analysis.bands);
    });

    test('that holds none is told from one that does', () {
      expect(Analysis.decode(Uint8List(1)), isNull);
    });
  });
}
