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
  if (asciiAt(tail, 0, 3) == 'TAG') {
    end -= 128;
    final fields = {
      for (final (i, key) in const ['TITLE', 'ARTIST', 'ALBUM'].indexed)
        key: Uint8List.sublistView(tail, 3 + 30 * i, 33 + 30 * i),
    };
    final legacy = legacyEncodingOf([...fields.values]);
    for (final MapEntry(:key, :value) in fields.entries) {
      if (tags.fields.containsKey(key)) continue;
      final text = decodeLegacy(value, legacy).trim();
      // Cut off at 30 bytes, perhaps within a character
      tags.add(key, text.replaceFirst(RegExp('\uFFFD\$'), ''));
    }

    fill('TITLE', 3, 30);
    fill('ARTIST', 33, 30);
    fill('ALBUM', 63, 30);
  }
  final ape = r.at(end - 32, 32);
  if (asciiAt(ape, 0, 8) == 'APETAGEX') {
    final header = ape[23] & 0x80 != 0 ? 32 : 0;
    end = math.max(start, end - littleEndian(ape, 12, 4) - header);
  }
  tags.audioEnd = end;
  final b = r.at(start, 65536);
  for (var i = 0; i + 200 < b.length; i++) {
    if (b[i] != 0xFF || b[i + 1] & 0xE0 != 0xE0) continue;
    if (b[i + 1] & 0xF6 == 0xF0) {
      _readAdts(r, start + i, end, tags);
      return;
    }
    final versionBits = b[i + 1] >> 3 & 3;
    final layer = 4 - (b[i + 1] >> 1 & 3);
    final rateIndex = b[i + 2] >> 2 & 3;
    final bitIndex = b[i + 2] >> 4;
    if (versionBits == 1 || layer == 4 || rateIndex == 3) continue;
    if (bitIndex == 0 || bitIndex == 15) continue;
    final v1 = versionBits == 3;
    final rate =
        const [44100, 48000, 32000][rateIndex] ~/
        (v1
            ? 1
            : versionBits == 2
            ? 2
            : 4);
    final perFrame = layer == 1 ? 384 : (layer == 3 && !v1 ? 576 : 1152);
    final kbps = _bitrates[(v1, layer)]![bitIndex];
    final mono = b[i + 3] >> 6 == 3;
    tags.audioStart = start + i;
    int? frames;
    final xing = i + 4 + (v1 ? (mono ? 17 : 32) : (mono ? 9 : 17));
    final mark = asciiAt(b, xing, 4);
    if ((mark == 'Xing' || mark == 'Info') && b[xing + 7] & 1 != 0) {
      frames = bigEndian(b, xing + 8, 4);
    } else if (asciiAt(b, i + 36, 4) == 'VBRI') {
      frames = bigEndian(b, i + 50, 4);
    }
    tags.duration = Duration(
      microseconds: frames != null
          ? frames * perFrame * 1000000 ~/ rate
          : (end - start - i) * 8000 ~/ kbps,
    );
    return;
  }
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
