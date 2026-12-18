import 'dart:math' as math;
import 'dart:typed_data';

/// What is in a song: where its sound starts and ends, and its spectrum over
/// time, from one pass over its decoded audio.
class Analysis {
  Analysis({required this.sound, required this.length, required this.bands})
    : assert(bands.length % 3 == 0);

  /// The PCM an analysis reads: signed 16-bit mono at this rate. High enough
  /// for the moodbar's top band, which starts at 15.5 kHz.
  static const rate = 32000;

  /// Quieter than this, as a fraction of full scale, is silence (-60 dBFS).
  static const silence = 0.001;

  static const _slices = 1000;

  /// Where the sound starts and ends, or null for a file silent throughout.
  final ({Duration start, Duration end})? sound;

  /// How long the decoded audio is.
  final Duration length;

  /// The energy of the low, middle, and high bands of each slice, in turn,
  /// not normalized.
  final Float32List bands;

  int get slices => bands.length ~/ 3;

  /// The middle of slice [i], as a fraction of [length].
  double at(int i) => (i + 0.5) / slices;

  /// Each slice's loudness in dB below the loudest one, from 0 down.
  late final Float32List loudness = () {
    final out = Float32List(slices);
    var top = 0.0;
    for (var i = 0; i < slices; i++) {
      final sum = bands[3 * i] + bands[3 * i + 1] + bands[3 * i + 2];
      out[i] = sum;
      top = math.max(top, sum);
    }
    for (var i = 0; i < slices; i++) {
      out[i] = top == 0 || out[i] == 0
          ? double.negativeInfinity
          : 20 * math.log(out[i] / top) / math.ln10;
    }
    return out;
  }();

  /// Each slice's height in a waveform, from 0 to 1: its loudness in dB,
  /// spread over the range most of the song's sound falls in, so that a
  /// heavily compressed song still shows its quiet and loud parts.
  late final Float32List levels = () {
    final sound = this.sound;
    final heard = <double>[
      for (var i = 0; i < slices; i++)
        if (loudness[i].isFinite &&
            (sound == null ||
                at(i) * length.inMicroseconds >= sound.start.inMicroseconds &&
                    at(i) * length.inMicroseconds <= sound.end.inMicroseconds))
          loudness[i],
    ]..sort();
    final out = Float32List(slices);
    if (heard.isEmpty) return out;
    final quiet = heard[(heard.length * 0.05).floor()];
    final high =
        heard[math.min(heard.length - 1, (heard.length * 0.95).floor())];
    // A song this even in loudness throughout draws as tall bars, not as
    // its slight differences stretched to full height.
    final low = math.min(quiet, high - 6);
    final range = high - low;
    for (var i = 0; i < slices; i++) {
      final db = loudness[i];
      out[i] = db.isFinite ? ((db - low) / range).clamp(0, 1) : 0;
    }
    return out;
  }();

  /// The moodbar's red, green and blue of each slice in turn, from 0 to 1.
  late final Float32List mood = () {
    final out = Float32List.fromList(bands);
    for (var band = 0; band < 3; band++) {
      _normalize(out, band);
    }
    return out;
  }();

  /// Spreads one band over 0 to 1, ignoring its outliers, as Clementine's
  /// moodbar does.
  static void _normalize(Float32List values, int band) {
    final n = values.length ~/ 3;
    if (n == 0) return;
    double value(int i) => values[3 * i + band];
    var low = value(0), high = value(0);
    for (var i = 1; i < n; i++) {
      low = math.min(low, value(i));
      high = math.max(high, value(i));
    }
    bool inner(double v) => v != low && v != high;
    var avg = 0.0;
    for (var i = 0; i < n; i++) {
      if (inner(value(i))) avg += value(i) / n;
    }
    var above = 0.0, below = 0.0, na = 0, nb = 0;
    for (var i = 0; i < n; i++) {
      final v = value(i);
      if (!inner(v)) continue;
      if (v > avg) {
        above += v;
        na++;
      } else {
        below += v;
        nb++;
      }
    }
    above /= na;
    below /= nb;
    var farAbove = 0.0, farBelow = 0.0;
    na = 0;
    nb = 0;
    for (var i = 0; i < n; i++) {
      final v = value(i);
      if (!inner(v)) continue;
      if (v > above) {
        farAbove += v;
        na++;
      } else if (v < below) {
        farBelow += v;
        nb++;
      }
    }
    farAbove /= na;
    farBelow /= nb;
    // NaN where a group was empty, which max and min then pass over.
    final lowest = _max(avg + (below - avg) * 2, farBelow);
    final highest = _min(avg + (above - avg) * 2, farAbove);
    var delta = highest - lowest;
    if (delta == 0 || !delta.isFinite) delta = 1;
    final from = lowest.isFinite ? lowest : 0;
    for (var i = 0; i < n; i++) {
      final v = (value(i) - from) / delta;
      values[3 * i + band] = v.isFinite ? v.clamp(0, 1) : 0;
    }
  }

  static double _max(double a, double b) =>
      a.isNaN ? b : (b.isNaN ? a : math.max(a, b));
  static double _min(double a, double b) =>
      a.isNaN ? b : (b.isNaN ? a : math.min(a, b));

  static const _magic = 0x4E5A4131; // NZA1
  static const _header = 32;

  Uint8List encode() {
    final data = ByteData(_header + bands.length * 4)
      ..setUint32(0, _magic)
      ..setInt64(4, sound?.start.inMicroseconds ?? -1)
      ..setInt64(12, sound?.end.inMicroseconds ?? -1)
      ..setInt64(20, length.inMicroseconds)
      ..setInt32(28, slices);
    for (var i = 0; i < bands.length; i++) {
      data.setFloat32(_header + 4 * i, bands[i]);
    }
    return data.buffer.asUint8List();
  }

  /// Null for anything [encode] did not make.
  static Analysis? decode(Uint8List bytes) {
    if (bytes.length < _header) return null;
    final data = ByteData.sublistView(bytes);
    if (data.getUint32(0) != _magic) return null;
    final count = data.getInt32(28);
    if (count < 0 || bytes.length != _header + count * 12) return null;
    final start = data.getInt64(4), end = data.getInt64(12);
    return Analysis(
      sound: start < 0
          ? null
          : (
              start: Duration(microseconds: start),
              end: Duration(microseconds: end),
            ),
      length: Duration(microseconds: data.getInt64(20)),
      bands: Float32List.fromList([
        for (var i = 0; i < count * 3; i++) data.getFloat32(_header + 4 * i),
      ]),
    );
  }
}

/// Builds an [Analysis] from PCM fed to it in pieces of any size.
class AnalysisBuilder {
  /// [samples] is how many samples will be fed in all.
  AnalysisBuilder(this.samples)
    : _slices = math.max(1, math.min(Analysis._slices, samples ~/ _size)) {
    _sums = Float64List(_slices * 3);
    _counts = Int32List(_slices);
  }

  final int samples;
  final int _slices;
  late final Float64List _sums;
  late final Int32List _counts;

  static const _size = 256;
  static const _bins = _size ~/ 2;

  /// The frequencies where Clementine's Bark bands begin.
  static const _bark = [
    100, 200, 300, 400, 510, 630, 770, 920, 1080, 1270, 1480, 1720, //
    2000, 2320, 2700, 3150, 3700, 4400, 5300, 6400, 7700, 9500, 12000, 15500,
  ];

  /// The Bark band of each FFT bin, as Clementine maps them.
  static final _barkOf = () {
    final table = Int32List(_bins + 1);
    var band = 0;
    for (var i = 0; i <= _bins; i++) {
      final frequency =
          ((Analysis.rate ~/ 2) * i + Analysis.rate ~/ 4) ~/ _bins;
      if (band < _bark.length - 1 && frequency >= _bark[band]) band++;
      table[i] = band;
    }
    return table;
  }();

  static final _window = Float64List.fromList([
    for (var i = 0; i < _size; i++)
      0.5 - 0.5 * math.cos(2 * math.pi * i / (_size - 1)),
  ]);

  /// Scales a bin's magnitude so that a full-scale sine reads about 1.
  static final _scale = 2 / _window.fold(0.0, (a, b) => a + b);

  final _frame = Float64List(_size);
  final _re = Float64List(_size);
  final _im = Float64List(_size);
  int _filled = 0;
  int _seen = 0;
  int _frames = 0;
  int? _first;
  int? _last;

  static const _threshold = Analysis.silence * 32768;

  void add(Int16List pcm) {
    for (var i = 0; i < pcm.length; i++) {
      final sample = pcm[i];
      if (sample.abs() >= _threshold) {
        _first ??= _seen;
        _last = _seen;
      }
      _seen++;
      _frame[_filled++] = sample / 32768;
      if (_filled == _size) {
        _addFrame();
        _filled = 0;
      }
    }
  }

  void _addFrame() {
    for (var i = 0; i < _size; i++) {
      _re[i] = _frame[i] * _window[i];
      _im[i] = 0;
    }
    _fft(_re, _im);
    final bark = Float64List(_bark.length);
    for (var i = 0; i < _bins; i++) {
      final magnitude = math.sqrt(_re[i] * _re[i] + _im[i] * _im[i]) * _scale;
      bark[_barkOf[i]] += magnitude;
    }
    final rgb = Float64List(3);
    for (var i = 0; i < _bark.length; i++) {
      rgb[i * 3 ~/ _bark.length] += bark[i] * bark[i];
    }
    final start = _frames * _size;
    final slice = math.min(_slices - 1, start * _slices ~/ samples);
    for (var c = 0; c < 3; c++) {
      _sums[slice * 3 + c] += math.sqrt(rgb[c]);
    }
    _counts[slice]++;
    _frames++;
  }

  Analysis finish() {
    final bands = Float32List(_slices * 3);
    for (var i = 0; i < _slices; i++) {
      final n = _counts[i];
      if (n == 0) continue;
      for (var c = 0; c < 3; c++) {
        bands[i * 3 + c] = _sums[i * 3 + c] / n;
      }
    }
    Duration time(int sample) =>
        Duration(microseconds: sample * 1000000 ~/ Analysis.rate);
    // Sound this close to an edge of the file runs on from the song beside
    // it, as on a gapless album, and must not be cut there.
    const edge = Analysis.rate ~/ 1000;
    final first = _first, last = _last;
    return Analysis(
      sound: first == null
          ? null
          : (
              start: time(first < edge ? 0 : first),
              end: time(_seen - last! - 1 < edge ? _seen : last + 1),
            ),
      length: time(_seen),
      bands: bands,
    );
  }

  static void _fft(Float64List re, Float64List im) {
    final n = re.length;
    for (var i = 1, j = 0; i < n; i++) {
      var bit = n >> 1;
      for (; j & bit != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        var t = re[i];
        re[i] = re[j];
        re[j] = t;
        t = im[i];
        im[i] = im[j];
        im[j] = t;
      }
    }
    for (var len = 2; len <= n; len <<= 1) {
      final angle = -2 * math.pi / len;
      final wr = math.cos(angle), wi = math.sin(angle);
      for (var i = 0; i < n; i += len) {
        var cr = 1.0, ci = 0.0;
        for (var k = 0; k < len ~/ 2; k++) {
          final a = i + k, b = a + len ~/ 2;
          final tr = re[b] * cr - im[b] * ci;
          final ti = re[b] * ci + im[b] * cr;
          re[b] = re[a] - tr;
          im[b] = im[a] - ti;
          re[a] += tr;
          im[a] += ti;
          final next = cr * wr - ci * wi;
          ci = cr * wi + ci * wr;
          cr = next;
        }
      }
    }
  }
}
