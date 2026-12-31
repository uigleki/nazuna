import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../east_asian.dart';
import '../utf16.dart';
import 'reader.dart';
import 'tags.dart';

int syncsafe(List<int> b, int at) =>
    b[at] << 21 | b[at + 1] << 14 | b[at + 2] << 7 | b[at + 3];

Uint8List _unsync(Uint8List b) {
  final out = BytesBuilder(copy: false);
  var from = 0;
  for (var i = 0; i + 1 < b.length; i++) {
    if (b[i] == 0xFF && b[i + 1] == 0) {
      out.add(Uint8List.sublistView(b, from, i + 1));
      from = i + 2;
      i++;
    }
  }
  out.add(Uint8List.sublistView(b, from));
  return out.takeBytes();
}

const _id3Names = {
  'TIT2': 'TITLE',
  'TSOT': 'TITLESORT',
  'TPE1': 'ARTIST',
  'TSOP': 'ARTISTSORT',
  'TPE2': 'ALBUMARTIST',
  'TALB': 'ALBUM',
  'TSOA': 'ALBUMSORT',
  'TCON': 'GENRE',
  'TLAN': 'LANGUAGE',
  'TRCK': 'TRACKNUMBER',
  'TPOS': 'DISCNUMBER',
  'TDRC': 'DATE',
  'TYER': 'DATE',
  'TT2': 'TITLE',
  'TST': 'TITLESORT',
  'TP1': 'ARTIST',
  'TSP': 'ARTISTSORT',
  'TP2': 'ALBUMARTIST',
  'TAL': 'ALBUM',
  'TSA': 'ALBUMSORT',
  'TCO': 'GENRE',
  'TLA': 'LANGUAGE',
  'TRK': 'TRACKNUMBER',
  'TPA': 'DISCNUMBER',
  'TYE': 'DATE',
};

void readId3(Uint8List tag, Tags tags, bool withPicture) {
  final version = tag[3];
  var body = Uint8List.sublistView(tag, 10);
  if (version < 4 && tag[5] & 0x80 != 0) body = _unsync(body);
  var at = 0;
  if (tag[5] & 0x40 != 0 && version > 2 && body.length > 4) {
    at = version == 4 ? syncsafe(body, 0) : bigEndian(body, 0, 4) + 4;
  }
  final frames = <(String, Uint8List)>[];
  final idSize = version == 2 ? 3 : 4;
  final headSize = version == 2 ? 6 : 10;
  while (at + headSize <= body.length && body[at] != 0) {
    final id = asciiAt(body, at, idSize);
    final size = switch (version) {
      2 => bigEndian(body, at + 3, 3),
      4 => syncsafe(body, at + 4),
      _ => bigEndian(body, at + 4, 4),
    };
    final flags = version == 2 ? 0 : body[at + 9];
    at += headSize;
    if (size <= 0 || at + size > body.length) break;
    var data = Uint8List.sublistView(body, at, at + size);
    at += size;
    if (version == 4) {
      if (flags & 0x01 != 0 && data.length > 4) {
        data = Uint8List.sublistView(data, 4);
      }
      if (flags & 0x02 != 0) data = _unsync(data);
      if (flags & 0x0C != 0) continue;
    } else if (version == 3 && flags & 0xC0 != 0) {
      continue;
    }
    if (data.isNotEmpty) frames.add((id, data));
  }
  final legacy = legacyEncodingOf([
    for (final (id, data) in frames)
      if (data[0] == 0 && _isText(id)) data,
  ]);
  for (final (id, data) in frames) {
    _readFrame(id, data, tags, withPicture, legacy);
  }
}

bool _isText(String id) => id.startsWith('T') || id == 'USLT' || id == 'ULT';

/// The Chinese or Japanese encoding of the [texts] of one file, which many taggers wrote while declaring Latin-1.
/// Found from all of them together, as one alone may pass for several.
/// Null for UTF-8 and Western text, which each text tells by itself.
Encoding? legacyEncodingOf(List<Uint8List> texts) {
  final all = BytesBuilder(copy: false);
  for (final text in texts) {
    if (_surelyUtf8(text) != null) continue;
    all
      ..add(text)
      // Keeps the end of one from joining the start of the next
      ..addByte(0);
  }
  final bytes = all.takeBytes();
  return _tryUtf8(bytes) == null ? eastAsianEncodingOf(bytes) : null;
}

void _readFrame(
  String id,
  Uint8List data,
  Tags tags,
  bool withPicture,
  Encoding? legacy,
) {
  final encoding = data[0];
  if (id == 'TXXX' || id == 'TXX') {
    final (key, rest) = _cut(data, 1, encoding, legacy);
    for (final value in _id3Text(data, rest, encoding, legacy)) {
      tags.add(key, value);
    }
  } else if (id.startsWith('T')) {
    final name = _id3Names[id];
    if (name == null) return;
    for (final value in _id3Text(data, 1, encoding, legacy)) {
      for (final v in name == 'GENRE' ? _genresIn(value) : {value}) {
        tags.add(name, v);
      }
    }
  } else if (id == 'USLT' || id == 'ULT') {
    if (data.length < 5) return;
    final (_, rest) = _cut(data, 4, encoding, legacy);
    tags.add('LYRICS', _decode(data.sublist(rest), encoding, legacy));
  } else if (id == 'SYLT' || id == 'SLT') {
    _readSylt(data, encoding, tags, legacy);
  } else if (withPicture && id == 'APIC') {
    final mimeEnd = data.indexOf(0, 1);
    if (mimeEnd < 0 || mimeEnd + 2 > data.length) return;
    final (_, rest) = _cut(data, mimeEnd + 2, encoding, legacy);
    tags.addPicture(data[mimeEnd + 1], Uint8List.sublistView(data, rest));
  } else if (withPicture && id == 'PIC' && data.length > 6) {
    final (_, rest) = _cut(data, 5, encoding, legacy);
    tags.addPicture(data[4], Uint8List.sublistView(data, rest));
  }
}

void _readSylt(Uint8List data, int encoding, Tags tags, Encoding? legacy) {
  // Timestamp format 2 is milliseconds; content type 1 is lyrics
  if (data.length < 7 || data[4] != 2 || data[5] != 1) return;
  var (_, at) = _cut(data, 6, encoding, legacy);
  final out = StringBuffer();
  while (at < data.length) {
    final (text, next) = _cut(data, at, encoding, legacy);
    if (next + 4 > data.length) break;
    final ms = bigEndian(data, next, 4);
    final clean = text.replaceAll('\n', '');
    final m = (ms ~/ 60000).toString().padLeft(2, '0');
    final s = (ms % 60000 / 1000).toStringAsFixed(2).padLeft(5, '0');
    out.writeln('[$m:$s]$clean');
    at = next + 4;
  }
  tags.add('SYNCEDLYRICS', out.toString());
}

/// Decodes a terminated string at [from]; returns it and the index after it.
(String, int) _cut(Uint8List data, int from, int encoding, Encoding? legacy) {
  final wide = encoding == 1 || encoding == 2;
  var end = from;
  if (wide) {
    while (end + 1 < data.length && (data[end] != 0 || data[end + 1] != 0)) {
      end += 2;
    }
  } else {
    while (end < data.length && data[end] != 0) {
      end++;
    }
  }
  final next = math.min(data.length, end + (wide ? 2 : 1));
  return (
    _decode(data.sublist(from, math.min(end, data.length)), encoding, legacy),
    next,
  );
}

List<String> _id3Text(
  Uint8List data,
  int from,
  int encoding,
  Encoding? legacy,
) {
  final out = <String>[];
  var at = from;
  while (at < data.length) {
    final (text, next) = _cut(data, at, encoding, legacy);
    if (text.isNotEmpty) out.add(text);
    at = next;
  }
  return out;
}

String _decode(Uint8List b, int encoding, Encoding? legacy) =>
    switch (encoding) {
      1 => decodeUtf16(b, Endian.little)!.replaceAll('\u0000', ''),
      2 => decodeUtf16(b, Endian.big)!.replaceAll('\u0000', ''),
      3 => utf8.decode(b, allowMalformed: true).replaceAll('\u0000', ''),
      _ => decodeLegacy(b, legacy),
    };

/// Decodes text without an encoding of its own, as [legacy] if [legacyEncodingOf] found that for the whole file.
String decodeLegacy(Uint8List b, Encoding? legacy) {
  final text =
      _surelyUtf8(b) ?? legacy?.decode(b) ?? _tryUtf8(b) ?? latin1.decode(b);
  return text.replaceAll('\u0000', '');
}

/// Does the same for several texts parted by zeros.
List<String> decodeLegacyList(Uint8List b, Encoding? legacy) =>
    _id3Text(b, 0, 0, legacy);

/// [b] if it is UTF-8 with characters of three bytes, which no other encoding gives by chance.
/// One text of a file may be, where another program changed it.
String? _surelyUtf8(Uint8List b) => switch (_tryUtf8(b)) {
  final text? when text.codeUnits.any((c) => c >= 0x800) => text,
  _ => null,
};

String? _tryUtf8(Uint8List b) {
  try {
    return utf8.decode(b);
  } on FormatException {
    return null;
  }
}

const id3Genres = [
  'Blues', 'Classic Rock', 'Country', 'Dance', 'Disco', 'Funk', 'Grunge', //
  'Hip-Hop', 'Jazz', 'Metal', 'New Age', 'Oldies', 'Other', 'Pop', 'R&B',
  'Rap', 'Reggae', 'Rock', 'Techno', 'Industrial', 'Alternative', 'Ska',
  'Death Metal', 'Pranks', 'Soundtrack', 'Euro-Techno', 'Ambient', 'Trip-Hop',
  'Vocal', 'Jazz+Funk', 'Fusion', 'Trance', 'Classical', 'Instrumental',
  'Acid', 'House', 'Game', 'Sound Clip', 'Gospel', 'Noise', 'AlternRock',
  'Bass', 'Soul', 'Punk', 'Space', 'Meditative', 'Instrumental Pop',
  'Instrumental Rock', 'Ethnic', 'Gothic', 'Darkwave', 'Techno-Industrial',
  'Electronic', 'Pop-Folk', 'Eurodance', 'Dream', 'Southern Rock', 'Comedy',
  'Cult', 'Gangsta', 'Top 40', 'Christian Rap', 'Pop/Funk', 'Jungle',
  'Native American', 'Cabaret', 'New Wave', 'Psychedelic', 'Rave',
  'Showtunes', 'Trailer', 'Lo-Fi', 'Tribal', 'Acid Punk', 'Acid Jazz',
  'Polka', 'Retro', 'Musical', 'Rock & Roll', 'Hard Rock', 'Folk',
  'Folk-Rock', 'National Folk', 'Swing', 'Fast-Fusion', 'Bebop', 'Latin',
  'Revival', 'Celtic', 'Bluegrass', 'Avantgarde', 'Gothic Rock',
  'Progressive Rock', 'Psychedelic Rock', 'Symphonic Rock', 'Slow Rock',
  'Big Band', 'Chorus', 'Easy Listening', 'Acoustic', 'Humor', 'Speech',
  'Chanson', 'Opera', 'Chamber Music', 'Sonata', 'Symphony', 'Booty Bass',
  'Primus', 'Porn Groove', 'Satire', 'Slow Jam', 'Club', 'Tango', 'Samba',
  'Folklore', 'Ballad', 'Power Ballad', 'Rhythmic Soul', 'Freestyle', 'Duet',
  'Punk Rock', 'Drum Solo', 'A Cappella', 'Euro-House', 'Dance Hall', 'Goa',
  'Drum & Bass', 'Club-House', 'Hardcore', 'Terror', 'Indie', 'BritPop',
  'Afro-Punk', 'Polsk Punk', 'Beat', 'Christian Gangsta Rap', 'Heavy Metal',
  'Black Metal', 'Crossover', 'Contemporary Christian', 'Christian Rock',
  'Merengue', 'Salsa', 'Thrash Metal', 'Anime', 'J-pop', 'Synth-pop',
  'Abstract', 'Art Rock', 'Baroque', 'Bhangra', 'Big Beat', 'Breakbeat',
  'Chillout', 'Downtempo', 'Dub', 'EBM', 'Eclectic', 'Electro',
  'Electroclash', 'Emo', 'Experimental', 'Garage', 'Global', 'IDM',
  'Illbient', 'Industro-Goth', 'Jam Band', 'Krautrock', 'Leftfield', 'Lounge',
  'Math Rock', 'New Romantic', 'Nu-Breakz', 'Post-Punk', 'Post-Rock',
  'Psytrance', 'Shoegaze', 'Space Rock', 'Trop Rock', 'World Music',
  'Neoclassical', 'Audiobook', 'Audio Theater', 'Neue Deutsche Welle',
  'Podcast', 'Indie Rock', 'G-Funk', 'Dubstep', 'Garage Rock', 'Psybient',
];

final _genreCodes = RegExp(r'^(?:\(\d+\))+|^\d+$');

/// The names in [value], which ID3 may write as numbers with a name behind them, as in `(17)Rock`.
Set<String> _genresIn(String value) {
  final codes = _genreCodes.stringMatch(value);
  if (codes == null) return {value};
  final name = value.substring(codes.length).trim();
  final genres = {
    for (final code in RegExp(r'\d+').allMatches(codes))
      ?id3Genres.elementAtOrNull(int.parse(code[0]!)),
    if (name.isNotEmpty) name,
  };
  return genres.isEmpty ? {value} : genres;
}
