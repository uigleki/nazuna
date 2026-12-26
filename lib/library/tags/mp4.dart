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
  for (final (type, start, end) in _atoms(r, 0, r.length)) {
    if (type == 'mdat') {
      tags
        ..audioStart = start
        ..audioEnd = end;
    } else if (type == 'moov') {
      for (final (type, start, end) in _atoms(r, start, end)) {
        if (type == 'mvhd') {
          final b = r.at(start, 32);
          if (b.length < 32) continue;
          final wide = b[0] == 1;
          final scale = bigEndian(b, wide ? 20 : 12, 4);
          final length = wide ? bigEndian(b, 24, 8) : bigEndian(b, 16, 4);
          if (scale > 0) {
            tags.duration = Duration(microseconds: length * 1000000 ~/ scale);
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
    }
  }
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
