import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/playback/equalizer.dart';

void main() {
  test('knows its presets, and leaves a flat sound alone', () {
    final bass = Equalizer(on: true, gains: EqualizerPreset.bass.gains);
    expect(bass.preset, EqualizerPreset.bass);
    expect(bass.applied, EqualizerPreset.bass.gains);
    expect(bass.copyWith(on: false).applied, isNull);
    expect(const Equalizer(on: true).preset, EqualizerPreset.flat);
    expect(const Equalizer(on: true).applied, isNull);
    final custom = bass.copyWith(gains: [...bass.gains]..[9] = 1);
    expect(custom.preset, isNull);
  });

  test('reads back what it wrote, within its range', () {
    final custom = Equalizer(
      on: true,
      gains: [for (var i = 0; i < equalizerBands.length; i++) i - 4.5],
    );
    expect(Equalizer.fromJson(custom.toJson()), custom);
    final loud = Equalizer.fromJson({
      'on': true,
      'gains': [99, -99, 0, 0, 0, 0, 0, 0, 0, 0],
    });
    expect(loud.gains.take(2), [equalizerRange, -equalizerRange]);
    expect(
      Equalizer.fromJson({
        'gains': [1, 2],
      }).gains,
      everyElement(0),
    );
  });
}
