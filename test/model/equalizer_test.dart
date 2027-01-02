import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/model/equalizer.dart';

void main() {
  final bass = Equalizer(on: true, gains: EqualizerPreset.bass.gains);

  group('the preset', () {
    test('is the one with the same gains', () {
      expect(bass.preset, EqualizerPreset.bass);
    });

    test('is none once a band is moved', () {
      final custom = bass.copyWith(gains: [...bass.gains]..[9] = 1);
      expect(custom.preset, isNull);
    });
  });

  group('the sound', () {
    test('takes the gains', () {
      expect(bass.applied, EqualizerPreset.bass.gains);
    });

    test('is left alone when the equalizer is off', () {
      expect(bass.copyWith(on: false).applied, isNull);
    });

    test('is left alone when it is flat', () {
      expect(const Equalizer(on: true).applied, isNull);
    });
  });

  group('saved', () {
    test('comes back as it was', () {
      expect(Equalizer.fromJson(bass.toJson()), bass);
    });

    test('with gains out of range is brought within it', () {
      final loud = Equalizer.fromJson({
        'gains': [99, -99, 0, 0, 0, 0, 0, 0, 0, 0],
      });
      expect(loud.gains.take(2), [equalizerRange, -equalizerRange]);
    });

    test('with other bands is flat', () {
      final other = Equalizer.fromJson({
        'gains': [1, 2],
      });
      expect(other.gains, everyElement(0));
    });
  });
}
