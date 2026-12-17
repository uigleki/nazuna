import 'dart:math' as math;

enum ReplayGainMode { off, track, album }

/// How songs are evened out by their ReplayGain tags.
class ReplayGain {
  const ReplayGain({
    this.mode = ReplayGainMode.track,
    this.preamp = 0,
    this.untagged = 0,
    this.preventClipping = true,
  });

  factory ReplayGain.fromJson(Map<Object?, Object?> json) {
    double db(String key) => ((json[key] as num?)?.toDouble() ?? 0).clamp(
      -replayGainRange,
      replayGainRange,
    );
    return ReplayGain(
      mode:
          ReplayGainMode.values.asNameMap()[json['mode']] ??
          ReplayGainMode.track,
      preamp: db('preamp'),
      untagged: db('untagged'),
      preventClipping: json['preventClipping'] != false,
    );
  }

  final ReplayGainMode mode;

  /// Added to the tagged gain, in dB.
  final double preamp;

  /// The gain of songs without tags, in dB.
  final double untagged;

  /// Whether the tagged peak caps the gain. Songs without a peak tag are
  /// left uncapped, since assuming a full-scale peak would keep any gain
  /// from raising them.
  final bool preventClipping;

  ReplayGain copyWith({
    ReplayGainMode? mode,
    double? preamp,
    double? untagged,
    bool? preventClipping,
  }) => ReplayGain(
    mode: mode ?? this.mode,
    preamp: preamp ?? this.preamp,
    untagged: untagged ?? this.untagged,
    preventClipping: preventClipping ?? this.preventClipping,
  );

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'preamp': preamp,
    'untagged': untagged,
    'preventClipping': preventClipping,
  };

  @override
  bool operator ==(Object other) =>
      other is ReplayGain &&
      other.mode == mode &&
      other.preamp == preamp &&
      other.untagged == untagged &&
      other.preventClipping == preventClipping;

  @override
  int get hashCode => Object.hash(mode, preamp, untagged, preventClipping);
}

/// How far [ReplayGain.preamp] and [ReplayGain.untagged] go either way, in dB.
const replayGainRange = 15.0;

/// A song's ReplayGain tags.
class Loudness {
  const Loudness({
    this.trackGain,
    this.trackPeak,
    this.albumGain,
    this.albumPeak,
  });

  factory Loudness.fromJson(List<Object?> json) {
    double? at(int i) => (json[i] as num?)?.toDouble();
    return Loudness(
      trackGain: at(0),
      trackPeak: at(1),
      albumGain: at(2),
      albumPeak: at(3),
    );
  }

  /// In dB.
  final double? trackGain;

  /// Linear, where 1 is full scale.
  final double? trackPeak;
  final double? albumGain;
  final double? albumPeak;

  List<double?> toJson() => [trackGain, trackPeak, albumGain, albumPeak];

  /// The linear factor to play the song at. Either mode falls back on the
  /// other's tags.
  double factor(ReplayGain settings) {
    if (settings.mode == ReplayGainMode.off) return 1;
    final album = settings.mode == ReplayGainMode.album
        ? albumGain != null
        : trackGain == null;
    final (gain, peak) = album
        ? (albumGain, albumPeak)
        : (trackGain, trackPeak);
    final db = gain == null ? settings.untagged : gain + settings.preamp;
    final factor = math.pow(10, db / 20).toDouble();
    if (!settings.preventClipping ||
        gain == null ||
        peak == null ||
        peak <= 0) {
      return factor;
    }
    return math.min(factor, 1 / peak);
  }
}
