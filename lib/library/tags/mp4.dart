import 'dart:convert';

import 'id3.dart';
import 'reader.dart';
import 'tags.dart';

const _mp4Names = {
  '©nam': 'TITLE',
  'sonm': 'TITLESORT',
  '©ART': 'ARTIST',
  'soar': 'ARTISTSORT',
  'aART': 'ALBUMARTIST',
  '©alb': 'ALBUM',
  'soal': 'ALBUMSORT',
  '©gen': 'GENRE',
  '©day': 'DATE',
  '©lyr': 'LYRICS',
};

void readMp4(Reader r, Tags tags, bool withPicture) {
  _Track? track;
  final samples = <int, int>{};
  var fragments = 0;
  for (final (type, start, end) in _atoms(r, 0, r.length)) {
    if (type == 'mdat') {
      tags
        ..audioStart = start
        ..audioEnd = end;
    } else if (type == 'moov') {
      for (final (type, start, end) in _atoms(r, start, end)) {
        if (type == 'mvhd') {
          if (_time(r, start) case (:final length, :final scale)?) {
            tags.duration = Duration(microseconds: length * 1000000 ~/ scale);
          }
        } else if (type == 'trak') {
          track ??= _audioTrack(r, start, end);
        } else if (type == 'mvex') {
          for (final (type, start, _) in _atoms(r, start, end)) {
            if (type != 'trex') continue;
            final b = r.at(start, 24);
            if (b.length < 24) continue;
            samples[bigEndian(b, 4, 4)] = bigEndian(b, 12, 4);
          }
        } else if (type == 'udta') {
          for (final (type, start, end) in _atoms(r, start, end)) {
            if (type != 'meta') continue;
            for (final (type, start, end) in _atoms(r, start + 4, end)) {
              if (type == 'ilst') _readIlst(r, start, end, tags, withPicture);
            }
          }
        }
      }
    } else if (type == 'moof' && track != null) {
      fragments += _fragmentLength(
        r,
        start,
        end,
        track,
        samples[track.id] ?? 0,
      );
    }
  }
  // Written as it was streamed, before its length was known
  if (tags.duration == Duration.zero && track != null) {
    tags.duration = Duration(microseconds: fragments * 1000000 ~/ track.scale);
  }
}

/// The audio of a file in fragments.
class _Track {
  const _Track(this.id, this.scale);

  final int id;

  /// How many units of its time make a second.
  final int scale;
}

/// The length and time scale that a `mvhd` or `mdhd` atom gives.
({int length, int scale})? _time(Reader r, int start) {
  final b = r.at(start, 32);
  if (b.length < 24 || b[0] == 1 && b.length < 32) return null;
  final wide = b[0] == 1;
  final scale = bigEndian(b, wide ? 20 : 12, 4);
  final length = wide ? bigEndian(b, 24, 8) : bigEndian(b, 16, 4);
  if (scale == 0) return null;
  // All ones for a length that isn't known
  final unknown = length == (wide ? -1 : 0xFFFFFFFF);
  return (length: unknown ? 0 : length, scale: scale);
}

_Track? _audioTrack(Reader r, int start, int end) {
  int? id;
  int? scale;
  var audio = false;
  for (final (type, start, end) in _atoms(r, start, end)) {
    if (type == 'tkhd') {
      final b = r.at(start, 24);
      if (b.length == 24) id = bigEndian(b, b[0] == 1 ? 20 : 12, 4);
    } else if (type == 'mdia') {
      for (final (type, start, _) in _atoms(r, start, end)) {
        if (type == 'mdhd') scale = _time(r, start)?.scale;
        if (type == 'hdlr') audio = asciiAt(r.at(start, 12), 8, 4) == 'soun';
      }
    }
  }
  return audio && id != null && scale != null ? _Track(id, scale) : null;
}

/// How long the samples of [track] in the `moof` atom between [start] and [end] last, in its time.
/// Each lasts [usual], unless its fragment says otherwise.
int _fragmentLength(Reader r, int start, int end, _Track track, int usual) {
  var length = 0;
  for (final (type, start, end) in _atoms(r, start, end)) {
    if (type != 'traf') continue;
    var sample = usual;
    for (final (type, start, end) in _atoms(r, start, end)) {
      if (type != 'tfhd' && type != 'trun') continue;
      final b = r.at(start, end - start);
      if (b.length < 8) break;
      final flags = bigEndian(b, 1, 3);
      if (type == 'tfhd') {
        if (bigEndian(b, 4, 4) != track.id) break;
        // A default length comes after the fields that these flags announce
        final at = 8 + (flags & 1 != 0 ? 8 : 0) + (flags & 2 != 0 ? 4 : 0);
        if (flags & 8 != 0 && at + 4 <= b.length) sample = bigEndian(b, at, 4);
        continue;
      }
      final count = bigEndian(b, 4, 4);
      if (flags & 0x100 == 0) {
        length += count * sample;
        continue;
      }
      final from = 8 + (flags & 1 != 0 ? 4 : 0) + (flags & 4 != 0 ? 4 : 0);
      // The length comes first of the fields each sample has
      var size = 4;
      for (final flag in const [0x200, 0x400, 0x800]) {
        if (flags & flag != 0) size += 4;
      }
      for (var i = 0; i < count && from + i * size + 4 <= b.length; i++) {
        length += bigEndian(b, from + i * size, 4);
      }
    }
  }
  return length;
}

Iterable<(String, int, int)> _atoms(Reader r, int start, int end) sync* {
  var at = start;
  while (at + 8 <= end) {
    final head = r.at(at, 16);
    if (head.length < 8) return;
    var size = bigEndian(head, 0, 4);
    var header = 8;
    if (size == 1 && head.length == 16) {
      size = bigEndian(head, 8, 8);
      header = 16;
    } else if (size == 0) {
      size = end - at;
    }
    if (size < header || at + size > end) return;
    yield (asciiAt(head, 4, 4), at + header, at + size);
    at += size;
  }
}

void _readIlst(Reader r, int start, int end, Tags tags, bool withPicture) {
  for (final (type, start, end) in _atoms(r, start, end)) {
    var name = _mp4Names[type];
    for (final (part, start, end) in _atoms(r, start, end)) {
      if (type == '----' && part == 'name') {
        name = utf8.decode(
          r.at(start + 4, end - start - 4),
          allowMalformed: true,
        );
      }
      if (part != 'data') continue;
      if (type == 'covr') {
        if (withPicture) tags.addPicture(3, r.at(start + 8, end - start - 8));
      } else if (type == 'trkn' || type == 'disk') {
        final b = r.at(start + 8, 4);
        if (b.length == 4) {
          tags.add(
            type == 'trkn' ? 'TRACKNUMBER' : 'DISCNUMBER',
            '${bigEndian(b, 2, 2)}',
          );
        }
      } else if (type == 'gnre') {
        final b = r.at(start + 8, 2);
        final number = b.length == 2 ? bigEndian(b, 0, 2) : 0;
        if (number > 0 && number <= id3Genres.length) {
          tags.add('GENRE', id3Genres[number - 1]);
        }
      } else if (name != null) {
        tags.add(
          name,
          utf8.decode(r.at(start + 8, end - start - 8), allowMalformed: true),
        );
      }
    }
  }
}
