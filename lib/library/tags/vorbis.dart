import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'reader.dart';
import 'tags.dart';

void readFlac(Reader r, int from, Tags tags, bool withPicture) {
  var at = from;
  while (true) {
    final head = r.at(at, 4);
    if (head.length < 4) break;
    final type = head[0] & 0x7F;
    final size = bigEndian(head, 1, 3);
    at += 4;
    if (type == 0) {
      final info = r.at(at, 34);
      if (info.length == 34) {
        final rate = bigEndian(info, 10, 3) >> 4;
        final samples = (info[13] & 0x0F) << 32 | bigEndian(info, 14, 4);
        if (rate > 0) {
          tags.duration = Duration(microseconds: samples * 1000000 ~/ rate);
        }
        final sum = info.sublist(18);
        if (sum.any((b) => b != 0)) {
          tags.audioId = sum
              .map((b) => b.toRadixString(16).padLeft(2, '0'))
              .join();
        }
      }
    } else if (type == 4) {
      readComments(r.at(at, size), 0, tags, withPicture);
    } else if (type == 6 && withPicture) {
      _readPictureBlock(r.at(at, size), tags);
    }
    at += size;
    if (head[0] & 0x80 != 0) break;
  }
  tags.audioStart = at;
}

void _readPictureBlock(Uint8List b, Tags tags) {
  if (b.length < 32) return;
  final type = bigEndian(b, 0, 4);
  var at = 8 + bigEndian(b, 4, 4);
  if (at + 4 > b.length) return;
  at += 4 + bigEndian(b, at, 4) + 16;
  if (at + 4 > b.length) return;
  final size = bigEndian(b, at, 4);
  at += 4;
  // Pictures above 16 MiB overflow the block size, so trust what is there.
  tags.addPicture(type, b.sublist(at, math.min(b.length, at + size)));
}

void readComments(Uint8List b, int from, Tags tags, bool withPicture) {
  if (b.length < from + 8) return;
  var at = from + 4 + littleEndian(b, from, 4);
  if (at + 4 > b.length) return;
  final count = littleEndian(b, at, 4);
  at += 4;
  for (var i = 0; i < count && at + 4 <= b.length; i++) {
    final size = littleEndian(b, at, 4);
    at += 4;
    if (at + size > b.length) break;
    final split = b.indexOf(0x3D, at);
    if (split > at && split < at + size) {
      final key = asciiAt(b, at, split - at).toUpperCase();
      final value = Uint8List.sublistView(b, split + 1, at + size);
      if (key == 'METADATA_BLOCK_PICTURE') {
        if (withPicture) {
          try {
            _readPictureBlock(
              base64.decode(asciiAt(value, 0, value.length)),
              tags,
            );
          } on FormatException {
            // A damaged picture must not hide the rest of the tags.
          }
        }
      } else {
        tags.add(switch (key) {
          'ALBUM ARTIST' || 'ALBUM_ARTIST' => 'ALBUMARTIST',
          _ => key,
        }, utf8.decode(value, allowMalformed: true));
      }
    }
    at += size;
  }
}
