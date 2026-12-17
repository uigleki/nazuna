import 'package:path/path.dart' as p;

import 'song.dart';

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

/// The songs an M3U playlist lists, in its order, and how many of its entries
/// are not in [library]. Relative entries are read from [folder] when it is
/// known, and otherwise matched by the end of the path, as are absolute
/// entries from another device.
({List<Song> songs, int missing}) readM3u(
  String text,
  List<Song> library, {
  String? folder,
}) {
  final byPath = {for (final s in library) s.path: s};
  final byName = <String, List<Song>>{};
  for (final song in library) {
    (byName[p.basename(song.path).toLowerCase()] ??= []).add(song);
  }

  Song? find(String entry) {
    final path = entry.replaceAll(r'\', '/');
    final exact = p.isAbsolute(path)
        ? byPath[p.normalize(path)]
        : folder == null
        ? null
        : byPath[p.normalize(p.join(folder, path))];
    if (exact != null) return exact;
    // The candidate sharing the most folders with the entry, from the file
    // up, and at least the folder holding it if the entry names one: names
    // like 01.flac are in every album.
    final parts = p.split(path.toLowerCase());
    Song? best;
    var most = parts.length > 1 ? 1 : 0;
    for (final song in byName[parts.last] ?? const <Song>[]) {
      final own = p.split(song.path.toLowerCase());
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
    if (line.startsWith('file://')) line = _pathOf(line);
    switch (find(line)) {
      case final song?:
        songs.add(song);
      case null:
        missing++;
    }
  }
  return (songs: songs, missing: missing);
}

/// The path of a file URL, whatever host it names, and as written where its
/// escapes are broken.
String _pathOf(String url) {
  final path = url.substring('file://'.length);
  final start = path.indexOf('/');
  final local = start < 0 ? path : path.substring(start);
  try {
    return Uri.decodeFull(local);
  } on ArgumentError {
    return local;
  } on FormatException {
    return local;
  }
}
