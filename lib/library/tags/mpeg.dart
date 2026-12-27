import 'dart:math' as math;
import 'dart:typed_data';

import 'id3.dart';
import 'reader.dart';
import 'tags.dart';

const _bitrates = {
  // Keyed by MPEG-1 or not, then layer
  (true, 1): [
    0,
    32,
    64,
    96,
    128,
    160,
    192,
    224,
    256,
    288,
    320,
    352,
    384,
    416,
    448,
  ],
  (true, 2): [
    0,
    32,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    160,
    192,
    224,
    256,
    320,
    384,
  ],
  (true, 3): [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
  (false, 1): [
    0,
    32,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    144,
    160,
    176,
    192,
    224,
    256,
  ],
  (false, 2): [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
  (false, 3): [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
};

void readMpeg(Reader r, int start, Tags tags) {
  var end = r.length;
  final tail = r.at(r.length - 128, 128);
  final hasId3v1 = asciiAt(tail, 0, 3) == 'TAG';
  if (hasId3v1) end -= 128;
  end = _readApe(r, start, end, tags);
  if (hasId3v1) _readId3v1(tail, tags);
  tags.audioEnd = end;
  final b = r.at(start, 65536);
  for (var i = 0; i + 200 < b.length; i++) {
    if (b[i] != 0xFF || b[i + 1] & 0xE0 != 0xE0) continue;
    if (b[i + 1] & 0xF6 == 0xF0) {
      _readAdts(r, start + i, end, tags);
      return;
    }
    final frame = _frameAt(b, i);
    if (frame == null) continue;
    tags.audioStart = start + i;
    int? frames;
    final side = frame.v1 ? (frame.mono ? 17 : 32) : (frame.mono ? 9 : 17);
    final xing = i + 4 + side;
    final mark = asciiAt(b, xing, 4);
    if ((mark == 'Xing' || mark == 'Info') && b[xing + 7] & 1 != 0) {
      frames = bigEndian(b, xing + 8, 4);
    } else if (asciiAt(b, i + 36, 4) == 'VBRI') {
      frames = bigEndian(b, i + 50, 4);
    }
    // Without a count, the first bitrate tells the length only if it stays
    if ((frames == null || frames == 0) && _varies(r, start + i, end, frame)) {
      frames = _countFrames(r, start + i, end, frame);
    }
    tags.duration = Duration(
      microseconds: frames != null && frames > 0
          ? frames * frame.samples * 1000000 ~/ frame.rate
          : (end - start - i) * 8000 ~/ frame.kbps,
    );
    return;
  }
}

void _readId3v1(Uint8List tag, Tags tags) {
  final fields = {
    for (final (i, key) in const ['TITLE', 'ARTIST', 'ALBUM'].indexed)
      key: Uint8List.sublistView(tag, 3 + 30 * i, 33 + 30 * i),
  };
  final legacy = legacyEncodingOf([...fields.values]);
  for (final MapEntry(:key, :value) in fields.entries) {
    if (tags.fields.containsKey(key)) continue;
    final text = decodeLegacy(value, legacy).trim();
    // Cut off at 30 bytes, perhaps within a character
    tags.add(key, text.replaceFirst(RegExp('\uFFFD\$'), ''));
  }
}

const _apeNames = {
  'ALBUM ARTIST': 'ALBUMARTIST',
  'TRACK': 'TRACKNUMBER',
  'DISC': 'DISCNUMBER',
  'YEAR': 'DATE',
};

/// Reads what is missing in [tags] from the APE tag that ends at [end], where MP3Gain keeps its ReplayGain.
/// Returns where the audio before it ends.
int _readApe(Reader r, int start, int end, Tags tags) {
  final footer = r.at(end - 32, 32);
  if (asciiAt(footer, 0, 8) != 'APETAGEX') return end;
  final size = littleEndian(footer, 12, 4);
  final header = footer[23] & 0x80 != 0 ? 32 : 0;
  final from = end - size;
  if (size < 32 || from - header < start) return math.max(start, from - header);
  final b = r.at(from, size - 32);
  final items = <(String, Uint8List)>[];
  var at = 0;
  while (at + 8 < b.length) {
    final length = littleEndian(b, at, 4);
    final binary = b[at + 4] & 6 != 0;
    final keyEnd = b.indexOf(0, at + 8);
    if (keyEnd < 0 || keyEnd + 1 + length > b.length) break;
    final key = asciiAt(b, at + 8, keyEnd - at - 8).toUpperCase();
    at = keyEnd + 1 + length;
    if (binary) continue;
    items.add((
      _apeNames[key] ?? key,
      Uint8List.sublistView(b, keyEnd + 1, at),
    ));
  }
  final legacy = legacyEncodingOf([for (final (_, text) in items) text]);
  final ape = Tags();
  // Another program may have changed the ID3 tag alone since, and these go together
  final known = [
    for (final group in ['ARTIST', 'REPLAYGAIN_TRACK', 'REPLAYGAIN_ALBUM'])
      if (tags.fields.keys.any((key) => key.startsWith(group))) group,
  ];
  for (final (key, text) in items) {
    if (known.any(key.startsWith)) continue;
    // Several values are parted by zeros
    var from = 0;
    while (from < text.length) {
      final zero = text.indexOf(0, from);
      final to = zero < 0 ? text.length : zero;
      ape.add(key, decodeLegacy(Uint8List.sublistView(text, from, to), legacy));
      from = to + 1;
    }
  }
  tags.fill(ape);
  return from - header;
}

/// What the header of an MPEG audio frame says, with the frame's [size] in bytes and its length in [samples].
typedef _Frame = ({
  bool v1,
  int layer,
  int rate,
  int kbps,
  bool mono,
  int samples,
  int size,
});

/// The frame whose header is at [i] in [b], or null if there is none.
_Frame? _frameAt(Uint8List b, int i) {
  if (i + 4 > b.length || b[i] != 0xFF || b[i + 1] & 0xE0 != 0xE0) return null;
  final versionBits = b[i + 1] >> 3 & 3;
  final layer = 4 - (b[i + 1] >> 1 & 3);
  final rateIndex = b[i + 2] >> 2 & 3;
  final bitIndex = b[i + 2] >> 4;
  if (versionBits == 1 || layer == 4 || rateIndex == 3) return null;
  if (bitIndex == 0 || bitIndex == 15) return null;
  final v1 = versionBits == 3;
  final rate =
      const [44100, 48000, 32000][rateIndex] ~/
      (v1
          ? 1
          : versionBits == 2
          ? 2
          : 4);
  final samples = layer == 1 ? 384 : (layer == 3 && !v1 ? 576 : 1152);
  final kbps = _bitrates[(v1, layer)]![bitIndex];
  final padding = b[i + 2] >> 1 & 1;
  // Layer 1 counts in slots of 4 bytes
  final slot = layer == 1 ? 4 : 1;
  return (
    v1: v1,
    layer: layer,
    rate: rate,
    kbps: kbps,
    mono: b[i + 3] >> 6 == 3,
    samples: samples,
    size: (samples * 125 * kbps ~/ rate ~/ slot + padding) * slot,
  );
}

bool _sameStream(_Frame a, _Frame b) =>
    a.v1 == b.v1 && a.layer == b.layer && a.rate == b.rate;

/// Whether the bitrate changes between a few places in the audio from [start] to [end], which starts with [first].
bool _varies(Reader r, int start, int end, _Frame first) {
  const places = 16;
  for (var place = 0; place < places; place++) {
    final b = r.at(start + (end - start) * place ~/ places, 8192);
    for (var i = 0; i < b.length; i++) {
      final frame = _frameAt(b, i);
      if (frame == null || !_sameStream(frame, first)) continue;
      // The audio itself may look like a header, but not twice in a row
      final next = _frameAt(b, i + frame.size);
      if (next == null || !_sameStream(next, first)) continue;
      if (frame.kbps != first.kbps || next.kbps != first.kbps) return true;
      break;
    }
  }
  return false;
}

int _countFrames(Reader r, int start, int end, _Frame first) {
  var frames = 0;
  var base = start;
  while (base < end) {
    final b = r.at(base, math.min(1 << 20, end - base));
    if (b.length < 4) break;
    var i = 0;
    while (i + 4 <= b.length) {
      final frame = _frameAt(b, i);
      if (frame == null || !_sameStream(frame, first)) {
        i++;
        continue;
      }
      frames++;
      i += frame.size;
    }
    base += i;
  }
  return frames;
}

void _readAdts(Reader r, int start, int end, Tags tags) {
  const rates = [
    96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, //
    11025, 8000, 7350,
  ];
  tags.audioStart = start;
  final b = r.at(start, 1 << 20);
  var at = 0;
  var frames = 0;
  var rate = 0;
  while (at + 7 <= b.length && b[at] == 0xFF && b[at + 1] & 0xF6 == 0xF0) {
    final index = b[at + 2] >> 2 & 0xF;
    if (index >= rates.length) break;
    rate = rates[index];
    final size = (b[at + 3] & 3) << 11 | b[at + 4] << 3 | b[at + 5] >> 5;
    if (size < 7) break;
    at += size;
    frames++;
  }
  if (frames == 0) return;
  final total = frames * (end - start) / at;
  tags.duration = Duration(microseconds: (total * 1024e6 / rate).round());
}
