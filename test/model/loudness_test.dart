import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/model/loudness.dart';

void main() {
  const track = ReplayGain(mode: ReplayGainMode.track);
  const album = ReplayGain(mode: ReplayGainMode.album);
  const untagged = Loudness();

  /// What [settings] do to a song of [loudness], in dB.
  double db(Loudness loudness, ReplayGain settings) =>
      20 * math.log(loudness.factor(settings)) / math.ln10;

  test('a song is left alone when ReplayGain is off', () {
    const loud = Loudness(trackGain: -6);
    expect(loud.factor(const ReplayGain()), 1);
  });

  group('the gain', () {
    const both = Loudness(trackGain: -6, albumGain: -11);

    test('is that of the track', () {
      expect(db(both, track), closeTo(-6, 1e-9));
    });

    test('is that of the album', () {
      expect(db(both, album), closeTo(-11, 1e-9));
    });

    test('of an album stands in for that of its track', () {
      expect(db(const Loudness(albumGain: -3), track), closeTo(-3, 1e-9));
    });

    test('of a track stands in for that of its album', () {
      expect(db(const Loudness(trackGain: -3), album), closeTo(-3, 1e-9));
    });

    test('takes the preamp on top', () {
      expect(db(both, track.copyWith(preamp: 3)), closeTo(-3, 1e-9));
    });
  });

  group('a song without tags', () {
    test('is left alone', () => expect(untagged.factor(track), 1));

    test('takes the gain for those, without the preamp', () {
      final settings = track.copyWith(untagged: -4, preamp: 5);
      expect(db(untagged, settings), closeTo(-4, 1e-9));
    });
  });

  group('the peak', () {
    const peaked = Loudness(trackGain: 20, trackPeak: 0.5);

    test('limits the gain, so that nothing clips', () {
      expect(peaked.factor(track), 2);
    });

    test('limits nothing when clipping is allowed', () {
      final settings = track.copyWith(preventClipping: false);
      expect(db(peaked, settings), closeTo(20, 1e-9));
    });

    test('limits nothing when it is not known', () {
      expect(db(const Loudness(trackGain: 20), track), closeTo(20, 1e-9));
    });
  });
}
