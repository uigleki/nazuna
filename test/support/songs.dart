import 'dart:math' as math;
import 'dart:typed_data';

import 'package:nazuna/data/database.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/analysis.dart';
import 'package:nazuna/library/search.dart';
import 'package:nazuna/library/sort.dart';
import 'package:nazuna/model/loudness.dart';
import 'package:nazuna/model/song.dart';

final _ids = <String>[];

/// A song without a file, known by its [name] in every test.
Song song(
  String name, {
  String artist = '',
  String album = '',
  List<String> genres = const [],
  String? path,
  Duration duration = const Duration(minutes: 3),
  Loudness loudness = const Loudness(),
  String date = '',
  int track = 0,
  int added = 0,
  String? artistSort,
}) => Song(
  id: (_ids.contains(name) ? _ids : (_ids..add(name))).indexOf(name) + 1,
  audioId: name,
  path: path ?? '/music/$name.flac',
  size: 0,
  modified: DateTime.utc(2026),
  title: name,
  artist: artist,
  artists: [if (artist.isNotEmpty) artist],
  album: album,
  albumArtist: '',
  genres: genres,
  languages: const [],
  track: track,
  disc: 0,
  date: date,
  duration: duration,
  loudness: loudness,
  cover: null,
  search: searchKey([name, artist, album]),
  sortKey: sortKeyOf(name),
  artistSort: artistSort,
  added: added,
);

extension AddSongs on Database {
  /// Adds [songs] as if their files were gone.
  Future<void> addSongs(List<Song> songs) => batch(
    (batch) => batch.insertAll(this.songs, [
      for (final s in songs)
        SongRow(
          id: s.id,
          audioId: s.audioId,
          durationMs: s.duration.inMilliseconds,
          addedAt: DateTime.utc(2026),
        ),
    ]),
  );

  /// Adds [songs] as an earlier scan found them.
  Future<void> addFiles(List<Song> songs) async {
    await addSongs(songs);
    await batch(
      (batch) => batch.insertAll(files, [for (final s in songs) s.toRow()]),
    );
  }
}

Listen listen(
  Song song, {
  int seconds = 180,
  PlayEnding ending = PlayEnding.stopped,
}) => Listen(song)
  ..time = Duration(seconds: seconds)
  ..ending = ending;

/// Mono PCM at [Analysis.rate]: each part lasts its seconds, as a chord at its peak level, or silence at zero.
Int16List pcm(List<(num, double)> parts) {
  final out = <int>[];
  for (final (seconds, level) in parts) {
    final n = (seconds * Analysis.rate).round();
    for (var i = 0; i < n; i++) {
      final t = i / Analysis.rate;
      final wave =
          (math.sin(2 * math.pi * 220 * t) +
              math.sin(2 * math.pi * 2500 * t) +
              math.sin(2 * math.pi * 9000 * t)) /
          3;
      out.add((wave * level * 32767).round());
    }
  }
  return Int16List.fromList(out);
}
