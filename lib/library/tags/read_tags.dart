import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'id3.dart';
import 'mp4.dart';
import 'mpeg.dart';
import 'ogg.dart';
import 'reader.dart';
import 'tags.dart';
import 'vorbis.dart';
import 'wav.dart';

/// Reads the tags of [path].
/// Never opens the file for writing.
Tags readTags(String path, {bool withPicture = false}) => _open(path, (reader) {
  final tags = Tags();
  _readAny(reader, tags, withPicture);
  tags.audioId ??= _audioId(reader, tags);
  return tags;
});

/// Reads only the picture of [path], without the audio that [Tags.audioId] takes.
/// Null if it is no longer the one with the [Tags.pictureId] [id], so that nothing is kept under the name of another.
Uint8List? readPicture(String path, String id) => _open(path, (reader) {
  final tags = Tags();
  _readAny(reader, tags, true);
  return tags.pictureId == id ? tags.picture : null;
});

T _open<T>(String path, T Function(Reader) read) {
  final file = File(path).openSync();
  try {
    return read(Reader(file));
  } finally {
    file.closeSync();
  }
}

void _readAny(Reader r, Tags tags, bool withPicture) {
  var start = 0;
  // Some files carry an ID3v2 tag in front of another format, whose own tags then say the same again.
  final id3 = Tags();
  while (true) {
    final head = r.at(start, 10);
    if (head.length < 10 || asciiAt(head, 0, 3) != 'ID3') break;
    final size = syncsafe(head, 6) + 10 + (head[5] & 0x10 != 0 ? 10 : 0);
    final tag = Tags();
    readId3(r.at(start, size), tag, withPicture);
    id3.fill(tag);
    start += size;
  }
  tags.audioStart = start;
  final head = r.at(start, 12);
  if (asciiAt(head, 0, 4) == 'fLaC') {
    readFlac(r, start + 4, tags, withPicture);
  } else if (asciiAt(head, 0, 4) == 'OggS') {
    readOgg(r, start, tags, withPicture);
  } else if (asciiAt(head, 4, 4) == 'ftyp') {
    readMp4(r, tags, withPicture);
  } else if (asciiAt(head, 0, 4) == 'RIFF' && asciiAt(head, 8, 4) == 'WAVE') {
    readWav(r, tags, withPicture);
  } else {
    tags.fill(id3);
    readMpeg(r, start, tags);
  }
  tags.fill(id3);
}

String _audioId(Reader r, Tags tags) {
  final end = tags.audioEnd ?? r.length;
  final size = math.max(0, end - tags.audioStart);
  final digest = md5.convert([
    ...utf8.encode('$size:'),
    ...r.at(tags.audioStart, math.min(sampleSize, size)),
    ...r.at(
      math.max(tags.audioStart, end - sampleSize),
      math.min(sampleSize, size),
    ),
  ]);
  return digest.toString();
}
