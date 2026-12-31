import 'dart:math' as math;
import 'dart:typed_data';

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
    final page = _pageAt(r, at);
    if (page == null) break;
    serial ??= page.serial;
    if (page.serial == serial) {
      final data = r.at(page.start, page.size);
      var used = 0;
      for (final part in page.lacing) {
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
    at = page.start + page.size;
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

/// A page with its data at [start], cut into the parts that [lacing] gives the sizes of.
typedef _Page = ({int serial, Uint8List lacing, int start, int size});

/// The page whose header is at [at], or null if there is none.
_Page? _pageAt(Reader r, int at) {
  final head = r.at(at, 27);
  if (head.length < 27 || asciiAt(head, 0, 4) != 'OggS') return null;
  final lacing = r.at(at + 27, head[26]);
  return (
    serial: littleEndian(head, 14, 4),
    lacing: lacing,
    start: at + 27 + head[26],
    size: lacing.fold(0, (a, b) => a + b),
  );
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
    final page = _pageAt(r, at);
    if (page == null) break;
    if (page.serial == serial) audio.add(r.at(page.start, page.size));
    at = page.start + page.size;
  }
  final data = audio.takeBytes();
  return identify(end, [
    Uint8List.sublistView(data, 0, math.min(sampleSize, data.length)),
  ]);
}
