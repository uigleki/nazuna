import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:nazuna/library/tags/tags.dart';

void main() {
  group('the loudness', () {
    test('is read with its unit', () {
      final tags = Tags()
        ..add('REPLAYGAIN_TRACK_GAIN', '-6.50 dB')
        ..add('REPLAYGAIN_TRACK_PEAK', '0.9')
        ..add('REPLAYGAIN_ALBUM_GAIN', '+3 dB');
      expect(tags.loudness.trackGain, -6.5);
      expect(tags.loudness.trackPeak, 0.9);
      expect(tags.loudness.albumGain, 3);
    });

    test('of Opus is brought to the same level', () {
      final tags = Tags()..add('R128_ALBUM_GAIN', '${-16 * 256}');
      expect(tags.loudness.albumGain, -11);
    });

    test('is unknown without tags', () {
      expect(Tags().loudness.trackGain, isNull);
    });
  });
}
