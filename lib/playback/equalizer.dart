import 'package:flutter/foundation.dart';

/// The centers of the bands, in Hz, an octave apart.
const equalizerBands = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];

/// How far a band goes up or down, in dB.
const equalizerRange = 12.0;

enum EqualizerPreset {
  flat([0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  bass([6, 5, 4, 2, 0, 0, 0, 0, 0, 0]),
  treble([0, 0, 0, 0, 0, 1, 2, 4, 5, 6]),
  vocal([-2, -2, -1, 1, 3, 3, 2, 1, 0, -1]),
  rock([4, 3, 2, 0, -1, -1, 1, 2, 3, 4]),
  pop([-1, 1, 2, 3, 2, 0, -1, -1, -1, -1]),
  electronic([4, 3, 1, 0, -2, 1, 0, 1, 3, 4]),
  jazz([2, 1, 0, 1, -1, -1, 0, 1, 2, 3]),
  classical([3, 2, 1, 0, 0, 0, -1, -1, 0, 2]);

  const EqualizerPreset(this.gains);

  final List<double> gains;
}

@immutable
class Equalizer {
  const Equalizer({this.on = false, this.gains = _flat});

  factory Equalizer.fromJson(Map<Object?, Object?> json) {
    final gains = json['gains'];
    return Equalizer(
      on: json['on'] == true,
      gains: gains is List && gains.length == equalizerBands.length
          ? [
              for (final g in gains)
                (double.tryParse('$g') ?? 0.0).clamp(
                  -equalizerRange,
                  equalizerRange,
                ),
            ]
          : _flat,
    );
  }

  static const _flat = <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

  final bool on;

  /// The gain of each of [equalizerBands], in dB.
  final List<double> gains;

  /// The preset these gains are, if any.
  EqualizerPreset? get preset => EqualizerPreset.values
      .where((p) => listEquals(p.gains, gains))
      .firstOrNull;

  /// The gains to apply, or null when the sound is left alone.
  List<double>? get applied =>
      on && preset != EqualizerPreset.flat ? gains : null;

  Equalizer copyWith({bool? on, List<double>? gains}) =>
      Equalizer(on: on ?? this.on, gains: gains ?? this.gains);

  Map<String, Object?> toJson() => {
    'on': on,
    'gains': [for (final g in gains) '$g'],
  };

  @override
  bool operator ==(Object other) =>
      other is Equalizer && other.on == on && listEquals(other.gains, gains);

  @override
  int get hashCode => Object.hash(on, Object.hashAll(gains));
}
