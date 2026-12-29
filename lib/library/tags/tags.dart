import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../model/loudness.dart';

/// What the app reads from a music file.
/// Text is kept exactly as tagged.
class Tags {
  final fields = <String, List<String>>{};
  Duration duration = Duration.zero;
  Uint8List? picture;

  /// Where the audio itself starts and ends, used to recognize a file after its name or its tags change.
  int audioStart = 0;
  int? audioEnd;
  String? audioId;

  bool _pictureIsFront = false;

  void add(String key, String value) {
    if (value.isEmpty) return;
    (fields[key.toUpperCase()] ??= []).add(value);
  }

  void addPicture(int type, Uint8List data) {
    if (data.isEmpty) return;
    if (picture == null || (type == 3 && !_pictureIsFront)) picture = data;
    if (type == 3) _pictureIsFront = true;
  }

  /// Takes from [other] only what is missing here.
  void fill(Tags other) {
    for (final MapEntry(:key, :value) in other.fields.entries) {
      fields.putIfAbsent(key, () => value);
    }
    if (picture == null && other.picture != null) {
      picture = other.picture;
      _pictureIsFront = other._pictureIsFront;
    }
  }

  String? get pictureId {
    final data = picture;
    if (data == null) return null;
    final start = math.min(sampleSize, data.length);
    final end = math.max(start, data.length - sampleSize);
    return identify(data.length, [
      Uint8List.sublistView(data, 0, start),
      Uint8List.sublistView(data, end),
    ]);
  }

  String? first(String key) => fields[key]?.first;
  List<String> all(String key) => fields[key] ?? const [];

  /// Values that a container may hold either as repeated fields or as one joined string.
  /// Only separators that tag formats define are split.
  List<String> list(String key) => [
    for (final value in all(key))
      for (final part in value.split(RegExp('\u0000|; ?')))
        if (part.trim().isNotEmpty) part.trim(),
  ];

  Loudness get loudness {
    double? number(String key) {
      final text = first(key);
      if (text == null) return null;
      final match = RegExp(r'[-+]?\d+(\.\d+)?').firstMatch(text);
      return match == null ? null : double.parse(match[0]!);
    }

    double? gain(String scope) {
      final db = number('REPLAYGAIN_${scope}_GAIN');
      if (db != null) return db;
      final r128 = number('R128_${scope}_GAIN');
      // R128 tags are Q7.8 relative to -23 LUFS; ReplayGain 2 uses -18.
      return r128 == null ? null : r128 / 256 + 5;
    }

    return Loudness(
      trackGain: gain('TRACK'),
      trackPeak: number('REPLAYGAIN_TRACK_PEAK'),
      albumGain: gain('ALBUM'),
      albumPeak: number('REPLAYGAIN_ALBUM_PEAK'),
    );
  }
}

/// How much of the audio, or of a picture, identifies it.
const sampleSize = 32 * 1024;

/// Names audio or a picture by its [length] and some [samples] of it.
String identify(int length, List<Uint8List> samples) {
  final bytes = BytesBuilder(copy: false)..add(utf8.encode('$length:'));
  samples.forEach(bytes.add);
  return md5.convert(bytes.takeBytes()).toString();
}
