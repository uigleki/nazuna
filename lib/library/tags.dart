import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../model/loudness.dart';
import 'utf16.dart';

/// What the app reads from a music file.
/// Text is kept exactly as tagged.
class Tags {
  final fields = <String, List<String>>{};
  Duration duration = Duration.zero;
  Uint8List? picture;

  /// Where the audio itself starts and ends, used to recognize a file after its name or its tags change.
  int audioStart = 0;
  int? audioEnd;
  String? audioId;

  bool _pictureIsFront = false;

  void add(String key, String value) {
    if (value.isEmpty) return;
    (fields[key.toUpperCase()] ??= []).add(value);
  }

  void addPicture(int type, Uint8List data) {
    if (data.isEmpty) return;
    if (picture == null || (type == 3 && !_pictureIsFront)) picture = data;
    if (type == 3) _pictureIsFront = true;
  }

  /// Takes from [other] only what is missing here.
  void fill(Tags other) {
    for (final MapEntry(:key, :value) in other.fields.entries) {
      fields.putIfAbsent(key, () => value);
    }
    if (picture == null && other.picture != null) {
      picture = other.picture;
      _pictureIsFront = other._pictureIsFront;
    }
  }

  String? get pictureId {
    final data = picture;
    if (data == null) return null;
    final start = math.min(_sample, data.length);
    final end = math.max(start, data.length - _sample);
    final sample = BytesBuilder(copy: false)
      ..add(utf8.encode('${data.length}:'))
      ..add(Uint8List.sublistView(data, 0, start))
      ..add(Uint8List.sublistView(data, end));
    return md5.convert(sample.takeBytes()).toString();
  }

  String? first(String key) => fields[key]?.first;
  List<String> all(String key) => fields[key] ?? const [];

  /// Values that a container may hold either as repeated fields or as one joined string.
  /// Only separators that tag formats define are split.
  List<String> list(String key) => [
    for (final value in all(key))
      for (final part in value.split(RegExp('\u0000|; ?')))
        if (part.trim().isNotEmpty) part.trim(),
  ];

  Loudness get loudness {
    double? number(String key) {
      final text = first(key);
      if (text == null) return null;
      final match = RegExp(r'[-+]?\d+(\.\d+)?').firstMatch(text);
      return match == null ? null : double.parse(match[0]!);
    }

    double? gain(String scope) {
      final db = number('REPLAYGAIN_${scope}_GAIN');
      if (db != null) return db;
      final r128 = number('R128_${scope}_GAIN');
      // R128 tags are Q7.8 relative to -23 LUFS; ReplayGain 2 uses -18.
      return r128 == null ? null : r128 / 256 + 5;
    }

    return Loudness(
      trackGain: gain('TRACK'),
      trackPeak: number('REPLAYGAIN_TRACK_PEAK'),
      albumGain: gain('ALBUM'),
      albumPeak: number('REPLAYGAIN_ALBUM_PEAK'),
    );
  }
}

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

T _open<T>(String path, T Function(_Reader) read) {
  final file = File(path).openSync();
  try {
    return read(_Reader(file));
  } finally {
    file.closeSync();
  }
}

class _Reader {
  _Reader(this.file) : length = file.lengthSync();

  final RandomAccessFile file;
  final int length;

  Uint8List at(int offset, int count) {
    if (offset < 0 || offset >= length || count <= 0) return Uint8List(0);
    file.setPositionSync(offset);
    return file.readSync(math.min(count, length - offset));
  }
}

int _be(List<int> b, int at, int count) {
  var value = 0;
  for (var i = 0; i < count; i++) {
    value = value << 8 | b[at + i];
  }
  return value;
}

int _le(List<int> b, int at, int count) {
  var value = 0;
  for (var i = count - 1; i >= 0; i--) {
    value = value << 8 | b[at + i];
  }
  return value;
}

String _ascii(List<int> b, int at, int count) =>
    b.length < at + count ? '' : latin1.decode(b.sublist(at, at + count));

void _readAny(_Reader r, Tags tags, bool withPicture) {
  var start = 0;
  // Some files carry an ID3v2 tag in front of another format, whose own tags then say the same again.
  final id3 = Tags();
  while (true) {
    final head = r.at(start, 10);
    if (head.length < 10 || _ascii(head, 0, 3) != 'ID3') break;
    final size = _syncsafe(head, 6) + 10 + (head[5] & 0x10 != 0 ? 10 : 0);
    final tag = Tags();
    _readId3(r.at(start, size), tag, withPicture);
    id3.fill(tag);
    start += size;
  }
  tags.audioStart = start;
  final head = r.at(start, 12);
  if (_ascii(head, 0, 4) == 'fLaC') {
    _readFlac(r, start + 4, tags, withPicture);
  } else if (_ascii(head, 0, 4) == 'OggS') {
    _readOgg(r, start, tags, withPicture);
  } else if (_ascii(head, 4, 4) == 'ftyp') {
    _readMp4(r, tags, withPicture);
  } else if (_ascii(head, 0, 4) == 'RIFF' && _ascii(head, 8, 4) == 'WAVE') {
    _readWav(r, tags, withPicture);
  } else {
    tags.fill(id3);
    _readMpeg(r, start, tags);
  }
  tags.fill(id3);
}

/// How much of the audio identifies a file.
const _sample = 32 * 1024;

String _audioId(_Reader r, Tags tags) {
  final end = tags.audioEnd ?? r.length;
  final size = math.max(0, end - tags.audioStart);
  final digest = md5.convert([
    ...utf8.encode('$size:'),
    ...r.at(tags.audioStart, math.min(_sample, size)),
    ...r.at(math.max(tags.audioStart, end - _sample), math.min(_sample, size)),
  ]);
  return digest.toString();
}

// --- ID3v2 ---------------------------------------------------------------

int _syncsafe(List<int> b, int at) =>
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

void _readId3(Uint8List tag, Tags tags, bool withPicture) {
  final version = tag[3];
  var body = Uint8List.sublistView(tag, 10);
  if (version < 4 && tag[5] & 0x80 != 0) body = _unsync(body);
  var at = 0;
  if (tag[5] & 0x40 != 0 && version > 2 && body.length > 4) {
    at = version == 4 ? _syncsafe(body, 0) : _be(body, 0, 4) + 4;
  }
  final idSize = version == 2 ? 3 : 4;
  final headSize = version == 2 ? 6 : 10;
  while (at + headSize <= body.length && body[at] != 0) {
    final id = _ascii(body, at, idSize);
    final size = switch (version) {
      2 => _be(body, at + 3, 3),
      4 => _syncsafe(body, at + 4),
      _ => _be(body, at + 4, 4),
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
    _readFrame(id, data, tags, withPicture);
  }
}

void _readFrame(String id, Uint8List data, Tags tags, bool withPicture) {
  if (data.isEmpty) return;
  final encoding = data[0];
  if (id == 'TXXX' || id == 'TXX') {
    final (key, rest) = _cut(data, 1, encoding);
    for (final value in _id3Text(data, rest, encoding)) {
      tags.add(key, value);
    }
  } else if (id.startsWith('T')) {
    final name = _id3Names[id];
    if (name == null) return;
    for (final value in _id3Text(data, 1, encoding)) {
      for (final v in name == 'GENRE' ? _genresIn(value) : {value}) {
        tags.add(name, v);
      }
    }
  } else if (id == 'USLT' || id == 'ULT') {
    if (data.length < 5) return;
    final (_, rest) = _cut(data, 4, encoding);
    tags.add('LYRICS', _decode(data.sublist(rest), encoding));
  } else if (id == 'SYLT' || id == 'SLT') {
    _readSylt(data, encoding, tags);
  } else if (withPicture && id == 'APIC') {
    final mimeEnd = data.indexOf(0, 1);
    if (mimeEnd < 0 || mimeEnd + 2 > data.length) return;
    final (_, rest) = _cut(data, mimeEnd + 2, encoding);
    tags.addPicture(data[mimeEnd + 1], data.sublist(rest));
  } else if (withPicture && id == 'PIC' && data.length > 6) {
    final (_, rest) = _cut(data, 5, encoding);
    tags.addPicture(data[4], data.sublist(rest));
  }
}

void _readSylt(Uint8List data, int encoding, Tags tags) {
  // Timestamp format 2 is milliseconds; content type 1 is lyrics
  if (data.length < 7 || data[4] != 2 || data[5] != 1) return;
  var (_, at) = _cut(data, 6, encoding);
  final out = StringBuffer();
  while (at < data.length) {
    final (text, next) = _cut(data, at, encoding);
    if (next + 4 > data.length) break;
    final ms = _be(data, next, 4);
    final clean = text.replaceAll('\n', '');
    final m = (ms ~/ 60000).toString().padLeft(2, '0');
    final s = (ms % 60000 / 1000).toStringAsFixed(2).padLeft(5, '0');
    out.writeln('[$m:$s]$clean');
    at = next + 4;
  }
  tags.add('SYNCEDLYRICS', out.toString());
}

/// Decodes a terminated string at [from]; returns it and the index after it.
(String, int) _cut(Uint8List data, int from, int encoding) {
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
    _decode(data.sublist(from, math.min(end, data.length)), encoding),
    next,
  );
}

List<String> _id3Text(Uint8List data, int from, int encoding) {
  final out = <String>[];
  var at = from;
  while (at < data.length) {
    final (text, next) = _cut(data, at, encoding);
    if (text.isNotEmpty) out.add(text);
    at = next;
  }
  return out;
}

String _decode(Uint8List b, int encoding) {
  switch (encoding) {
    case 1:
      return decodeUtf16(b, Endian.little)!.replaceAll('\u0000', '');
    case 2:
      return decodeUtf16(b, Endian.big)!.replaceAll('\u0000', '');
    case 3:
      return utf8.decode(b, allowMalformed: true).replaceAll('\u0000', '');
    default:
      // Many taggers wrote UTF-8 while declaring Latin-1
      try {
        return utf8.decode(b).replaceAll('\u0000', '');
      } on FormatException {
        return latin1.decode(b).replaceAll('\u0000', '');
      }
  }
}

const _genres = [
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
      ?_genres.elementAtOrNull(int.parse(code[0]!)),
    if (name.isNotEmpty) name,
  };
  return genres.isEmpty ? {value} : genres;
}

// --- FLAC and Vorbis comments --------------------------------------------

void _readFlac(_Reader r, int from, Tags tags, bool withPicture) {
  var at = from;
  while (true) {
    final head = r.at(at, 4);
    if (head.length < 4) break;
    final type = head[0] & 0x7F;
    final size = _be(head, 1, 3);
    at += 4;
    if (type == 0) {
      final info = r.at(at, 34);
      if (info.length == 34) {
        final rate = _be(info, 10, 3) >> 4;
        final samples = (info[13] & 0x0F) << 32 | _be(info, 14, 4);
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
      _readComments(r.at(at, size), 0, tags, withPicture);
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
  final type = _be(b, 0, 4);
  var at = 8 + _be(b, 4, 4);
  if (at + 4 > b.length) return;
  at += 4 + _be(b, at, 4) + 16;
  if (at + 4 > b.length) return;
  final size = _be(b, at, 4);
  at += 4;
  // Pictures above 16 MiB overflow the block size, so trust what is there.
  tags.addPicture(type, b.sublist(at, math.min(b.length, at + size)));
}

void _readComments(Uint8List b, int from, Tags tags, bool withPicture) {
  if (b.length < from + 8) return;
  var at = from + 4 + _le(b, from, 4);
  if (at + 4 > b.length) return;
  final count = _le(b, at, 4);
  at += 4;
  for (var i = 0; i < count && at + 4 <= b.length; i++) {
    final size = _le(b, at, 4);
    at += 4;
    if (at + size > b.length) break;
    final split = b.indexOf(0x3D, at);
    if (split > at && split < at + size) {
      final key = _ascii(b, at, split - at).toUpperCase();
      final value = Uint8List.sublistView(b, split + 1, at + size);
      if (key == 'METADATA_BLOCK_PICTURE') {
        if (withPicture) {
          try {
            _readPictureBlock(
              base64.decode(_ascii(value, 0, value.length)),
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

// --- Ogg -----------------------------------------------------------------

void _readOgg(_Reader r, int from, Tags tags, bool withPicture) {
  var at = from;
  final packets = <Uint8List>[];
  var packet = BytesBuilder();
  int? serial;
  var headers = 2;
  while (packets.length < headers) {
    final head = r.at(at, 27);
    if (head.length < 27 || _ascii(head, 0, 4) != 'OggS') break;
    final lacing = r.at(at + 27, head[26]);
    final size = lacing.fold(0, (a, b) => a + b);
    final page = _le(head, 14, 4);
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
  if (_ascii(info, 0, 8) == 'OpusHead') {
    skip = _le(info, 10, 2);
    _readComments(comments, 8, tags, withPicture);
  } else if (_ascii(info, 1, 6) == 'vorbis') {
    rate = _le(info, 12, 4);
    _readComments(comments, 7, tags, withPicture);
  } else if (_ascii(info, 1, 4) == 'FLAC') {
    rate = _be(info, 27, 3) >> 4;
    _readComments(comments, 4, tags, withPicture);
  }
  tags.audioStart = at;
  final tail = r.at(math.max(0, r.length - 65536), 65536);
  for (var i = tail.length - 27; i >= 0; i--) {
    if (tail[i] == 0x4F &&
        _ascii(tail, i, 4) == 'OggS' &&
        _le(tail, i + 14, 4) == serial) {
      final end = _le(tail, i + 6, 8);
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
  if (_ascii(info, 1, 6) == 'vorbis') return 3;
  if (_ascii(info, 1, 4) == 'FLAC' && info.length > 8) {
    return 1 + math.max(1, _be(info, 7, 2));
  }
  return 2;
}

/// Leaves out the page headers: a tagger renumbers every page when the comments before them grow.
String _oggAudioId(_Reader r, int from, int serial, int end) {
  final audio = BytesBuilder(copy: false);
  var at = from;
  while (audio.length < _sample) {
    final head = r.at(at, 27);
    if (head.length < 27 || _ascii(head, 0, 4) != 'OggS') break;
    final size = r.at(at + 27, head[26]).fold(0, (a, b) => a + b);
    at += 27 + head[26];
    if (_le(head, 14, 4) == serial) audio.add(r.at(at, size));
    at += size;
  }
  final data = audio.takeBytes();
  return md5.convert([
    ...utf8.encode('$end:'),
    ...data.take(_sample),
  ]).toString();
}

// --- MP4 -----------------------------------------------------------------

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

void _readMp4(_Reader r, Tags tags, bool withPicture) {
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
          final scale = _be(b, wide ? 20 : 12, 4);
          final length = wide ? _be(b, 24, 8) : _be(b, 16, 4);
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

Iterable<(String, int, int)> _atoms(_Reader r, int start, int end) sync* {
  var at = start;
  while (at + 8 <= end) {
    final head = r.at(at, 16);
    if (head.length < 8) return;
    var size = _be(head, 0, 4);
    var header = 8;
    if (size == 1 && head.length == 16) {
      size = _be(head, 8, 8);
      header = 16;
    } else if (size == 0) {
      size = end - at;
    }
    if (size < header || at + size > end) return;
    yield (_ascii(head, 4, 4), at + header, at + size);
    at += size;
  }
}

void _readIlst(_Reader r, int start, int end, Tags tags, bool withPicture) {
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
            '${_be(b, 2, 2)}',
          );
        }
      } else if (type == 'gnre') {
        final b = r.at(start + 8, 2);
        final number = b.length == 2 ? _be(b, 0, 2) : 0;
        if (number > 0 && number <= _genres.length) {
          tags.add('GENRE', _genres[number - 1]);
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

// --- WAV -----------------------------------------------------------------

const _infoNames = {
  'INAM': 'TITLE',
  'IART': 'ARTIST',
  'IPRD': 'ALBUM',
  'IGNR': 'GENRE',
  'ICRD': 'DATE',
  'ITRK': 'TRACKNUMBER',
  'ILNG': 'LANGUAGE',
};

void _readWav(_Reader r, Tags tags, bool withPicture) {
  var at = 12;
  var byteRate = 0;
  final info = Tags();
  while (at + 8 <= r.length) {
    final head = r.at(at, 8);
    if (head.length < 8) break;
    final id = _ascii(head, 0, 4);
    final size = math.min(_le(head, 4, 4), r.length - at - 8);
    at += 8;
    if (id == 'fmt ') {
      final b = r.at(at, 16);
      if (b.length == 16) byteRate = _le(b, 8, 4);
    } else if (id == 'data') {
      tags
        ..audioStart = at
        ..audioEnd = at + size;
      if (byteRate > 0) {
        tags.duration = Duration(microseconds: size * 1000000 ~/ byteRate);
      }
    } else if (id == 'id3 ' || id == 'ID3 ') {
      final b = r.at(at, size);
      if (b.length > 10) _readId3(b, tags, withPicture);
    } else if (id == 'LIST') {
      final b = r.at(at, size);
      var i = 4;
      while (_ascii(b, 0, 4) == 'INFO' && i + 8 <= b.length) {
        final length = _le(b, i + 4, 4);
        final name = _infoNames[_ascii(b, i, 4)];
        final end = math.min(b.length, i + 8 + length);
        if (name != null) info.add(name, _decode(b.sublist(i + 8, end), 0));
        i += 8 + length + length % 2;
      }
    }
    at += size + size % 2;
  }
  tags.fill(info);
}

// --- MPEG audio and ADTS -------------------------------------------------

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

void _readMpeg(_Reader r, int start, Tags tags) {
  var end = r.length;
  final tail = r.at(r.length - 128, 128);
  if (_ascii(tail, 0, 3) == 'TAG') {
    end -= 128;
    void fill(String key, int at, int count) {
      if (tags.fields.containsKey(key)) return;
      tags.add(key, _decode(tail.sublist(at, at + count), 0).trim());
    }

    fill('TITLE', 3, 30);
    fill('ARTIST', 33, 30);
    fill('ALBUM', 63, 30);
  }
  final ape = r.at(end - 32, 32);
  if (_ascii(ape, 0, 8) == 'APETAGEX') {
    final header = ape[23] & 0x80 != 0 ? 32 : 0;
    end = math.max(start, end - _le(ape, 12, 4) - header);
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
    final mark = _ascii(b, xing, 4);
    if ((mark == 'Xing' || mark == 'Info') && b[xing + 7] & 1 != 0) {
      frames = _be(b, xing + 8, 4);
    } else if (_ascii(b, i + 36, 4) == 'VBRI') {
      frames = _be(b, i + 50, 4);
    }
    tags.duration = Duration(
      microseconds: frames != null
          ? frames * perFrame * 1000000 ~/ rate
          : (end - start - i) * 8000 ~/ kbps,
    );
    return;
  }
}

void _readAdts(_Reader r, int start, int end, Tags tags) {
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
