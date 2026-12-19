import 'dart:convert';

import 'package:path/path.dart' as p;

import 'song.dart';

/// The text of a playlist file.
/// Plain .m3u files from Windows are often in its code page, Windows-1252 in the West, and some in UTF-16.
String decodeM3u(List<int> bytes) {
  if (bytes case [0xFF, 0xFE, ...]) return _utf16(bytes.skip(2), little: true);
  if (bytes case [0xFE, 0xFF, ...]) return _utf16(bytes.skip(2), little: false);
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return String.fromCharCodes([
      for (final b in bytes) b >= 0x80 && b < 0xA0 ? _cp1252[b - 0x80] : b,
    ]);
  }
}

String _utf16(Iterable<int> bytes, {required bool little}) {
  final list = bytes.toList();
  return String.fromCharCodes([
    for (var i = 0; i + 1 < list.length; i += 2)
      little ? list[i] | list[i + 1] << 8 : list[i] << 8 | list[i + 1],
  ]);
}

/// Windows-1252 from 0x80 to 0x9F, where it differs from Latin-1.
const _cp1252 = [
  0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F,
  0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178,
];

/// An extended M3U playlist of [songs], by their absolute paths.
String writeM3u(List<Song> songs) {
  final out = StringBuffer('#EXTM3U\n');
  for (final song in songs) {
    final name = [
      if (song.artist.isNotEmpty) song.artist,
      song.title,
    ].join(' - ');
    out
      ..writeln('#EXTINF:${song.duration.inSeconds},$name')
      ..writeln(song.path);
  }
  return out.toString();
}

/// The songs an M3U playlist lists, in its order, and how many of its entries are not in [library].
/// Relative entries are read from [folder] when it is known, and otherwise matched by the end of the path, as are absolute entries from another device.
/// [paths] is the style of the paths in [library].
({List<Song> songs, int missing}) readM3u(
  String text,
  List<Song> library, {
  String? folder,
  p.Context? paths,
}) {
  final context = paths ?? p.context;
  final windows = context.style == p.Style.windows;

  /// The same for every way to write a path.
  String keyOf(String path) {
    final normal = context.normalize(path);
    return windows ? normal.toLowerCase() : normal;
  }

  final byPath = {for (final s in library) keyOf(s.path): s};
  final byName = <String, List<Song>>{};
  for (final song in library) {
    (byName[context.basename(song.path).toLowerCase()] ??= []).add(song);
  }

  Song? find(String entry) {
    final path = entry.replaceAll(r'\', '/');
    final exact = context.isAbsolute(path)
        ? byPath[keyOf(path)]
        : folder == null
        ? null
        : byPath[keyOf(context.join(folder, path))];
    if (exact != null) return exact;
    // The candidate sharing the most folders with the entry, from the file up, and at least the folder holding it if the entry names one: names like 01.flac are in every album.
    final parts = context.split(path.toLowerCase());
    Song? best;
    var most = parts.length > 1 ? 1 : 0;
    for (final song in byName[parts.last] ?? const <Song>[]) {
      final own = context.split(song.path.toLowerCase());
      var shared = 0;
      while (shared < parts.length &&
          shared < own.length &&
          parts[parts.length - 1 - shared] == own[own.length - 1 - shared]) {
        shared++;
      }
      if (shared > most) (best, most) = (song, shared);
    }
    return best;
  }

  final songs = <Song>[];
  var missing = 0;
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    var line = raw.trim();
    if (line.startsWith('\uFEFF')) line = line.substring(1);
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('file://')) line = _pathOf(line, shares: windows);
    switch (find(line)) {
      case final song?:
        songs.add(song);
      case null:
        missing++;
    }
  }
  return (songs: songs, missing: missing);
}

/// The path of a file URL, as written where its escapes are broken.
/// The host it names is a server only where the system has [shares] in its paths.
String _pathOf(String url, {required bool shares}) {
  final path = url.substring('file://'.length);
  final start = path.indexOf('/');
  final host = start < 0 ? '' : path.substring(0, start).toLowerCase();
  var local = start < 0 ? path : path.substring(start);
  if (RegExp('^/[A-Za-z]:').hasMatch(local)) {
    local = local.substring(1);
  } else if (shares && host.isNotEmpty && host != 'localhost') {
    local = '//$host$local';
  }
  try {
    return Uri.decodeFull(local);
  } on ArgumentError {
    return local;
  } on FormatException {
    return local;
  }
}
