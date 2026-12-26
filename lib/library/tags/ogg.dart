import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'reader.dart';
import 'tags.dart';
import 'vorbis.dart';

void readOgg(Reader r, int from, Tags tags, bool withPicture) {
  var at = from;
  final packets = <Uint8List>[];
  var packet = BytesBuilder();
  int? serial;
  var headers = 2;
  while (packets.length < headers) {
    final head = r.at(at, 27);
    if (head.length < 27 || asciiAt(head, 0, 4) != 'OggS') break;
    final lacing = r.at(at + 27, head[26]);
    final size = lacing.fold(0, (a, b) => a + b);
    final page = littleEndian(head, 14, 4);
    serial ??= page;
    if (page == serial) {
      final data = r.at(at + 27 + head[26], size);
      var used = 0;
      for (final part in lacing) {
        if (used + part > data.length) break;
        packet.add(Uint8List.sublistView(data, used, used + part));
        used += part;
        if (part < 255) {
          packets.add(packet.takeBytes());
          packet = BytesBuilder();
          if (packets.length == 1) headers = _oggHeaders(packets.first);
          if (packets.length == headers) break;
        }
      }
    }
    at += 27 + head[26] + size;
  }
  if (packets.length < 2) return;
  final info = packets[0];
  final comments = packets[1];
  var rate = 48000;
  var skip = 0;
  if (asciiAt(info, 0, 8) == 'OpusHead') {
    skip = littleEndian(info, 10, 2);
    readComments(comments, 8, tags, withPicture);
  } else if (asciiAt(info, 1, 6) == 'vorbis') {
    rate = littleEndian(info, 12, 4);
    readComments(comments, 7, tags, withPicture);
  } else if (asciiAt(info, 1, 4) == 'FLAC') {
    rate = bigEndian(info, 27, 3) >> 4;
    readComments(comments, 4, tags, withPicture);
  }
  tags.audioStart = at;
  final tail = r.at(math.max(0, r.length - 65536), 65536);
  for (var i = tail.length - 27; i >= 0; i--) {
    if (tail[i] == 0x4F &&
        asciiAt(tail, i, 4) == 'OggS' &&
        littleEndian(tail, i + 14, 4) == serial) {
      final end = littleEndian(tail, i + 6, 8);
      tags.audioId = _oggAudioId(r, at, serial!, end);
      final samples = end - skip;
      if (rate > 0 && samples > 0) {
        tags.duration = Duration(microseconds: samples * 1000000 ~/ rate);
      }
      break;
    }
  }
}

/// How many packets come before the audio, which starts on a page of its own.
int _oggHeaders(Uint8List info) {
  if (asciiAt(info, 1, 6) == 'vorbis') return 3;
  if (asciiAt(info, 1, 4) == 'FLAC' && info.length > 8) {
    return 1 + math.max(1, bigEndian(info, 7, 2));
  }
  return 2;
}

/// Leaves out the page headers: a tagger renumbers every page when the comments before them grow.
String _oggAudioId(Reader r, int from, int serial, int end) {
  final audio = BytesBuilder(copy: false);
  var at = from;
  while (audio.length < sampleSize) {
    final head = r.at(at, 27);
    if (head.length < 27 || asciiAt(head, 0, 4) != 'OggS') break;
    final size = r.at(at + 27, head[26]).fold(0, (a, b) => a + b);
    at += 27 + head[26];
    if (littleEndian(head, 14, 4) == serial) audio.add(r.at(at, size));
    at += size;
  }
  final data = audio.takeBytes();
  return md5.convert([
    ...utf8.encode('$end:'),
    ...data.take(sampleSize),
  ]).toString();
}
