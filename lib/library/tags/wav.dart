import 'dart:math' as math;
import 'dart:typed_data';

import 'id3.dart';
import 'reader.dart';
import 'tags.dart';

const _infoNames = {
  'INAM': 'TITLE',
  'IART': 'ARTIST',
  'IPRD': 'ALBUM',
  'IGNR': 'GENRE',
  'ICRD': 'DATE',
  'ITRK': 'TRACKNUMBER',
  'ILNG': 'LANGUAGE',
};

void readWav(Reader r, Tags tags, bool withPicture) {
  var at = 12;
  var byteRate = 0;
  final info = <(String, Uint8List)>[];
  while (at + 8 <= r.length) {
    final head = r.at(at, 8);
    if (head.length < 8) break;
    final id = asciiAt(head, 0, 4);
    final size = math.min(littleEndian(head, 4, 4), r.length - at - 8);
    at += 8;
    if (id == 'fmt ') {
      final b = r.at(at, 16);
      if (b.length == 16) byteRate = littleEndian(b, 8, 4);
    } else if (id == 'data') {
      tags
        ..audioStart = at
        ..audioEnd = at + size;
      if (byteRate > 0) {
        tags.duration = Duration(microseconds: size * 1000000 ~/ byteRate);
      }
    } else if (id == 'id3 ' || id == 'ID3 ') {
      final b = r.at(at, size);
      if (b.length > 10) readId3(b, tags, withPicture);
    } else if (id == 'LIST') {
      final b = r.at(at, size);
      var i = 4;
      while (asciiAt(b, 0, 4) == 'INFO' && i + 8 <= b.length) {
        final length = littleEndian(b, i + 4, 4);
        final name = _infoNames[asciiAt(b, i, 4)];
        final end = math.min(b.length, i + 8 + length);
        if (name != null) info.add((name, b.sublist(i + 8, end)));
        i += 8 + length + length % 2;
      }
    }
    at += size + size % 2;
  }
  final legacy = legacyEncodingOf([for (final (_, text) in info) text]);
  final read = Tags();
  for (final (name, text) in info) {
    read.add(name, decodeLegacy(text, legacy));
  }
  tags.fill(read);
}
