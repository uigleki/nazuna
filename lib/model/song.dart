import 'package:path/path.dart' as p;

import 'loudness.dart';

typedef SongVersion = (String path, int size, DateTime modified);

/// A file another app opens, to look for in the library.
/// Its [path] is null where the system gives none.
typedef OpenedFile = ({
  String name,
  String? path,
  bool Function(Song song) matches,
});

class Song {
  Song({
    required this.id,
    required this.audioId,
    required this.path,
    required this.size,
    required this.modified,
    required this.title,
    required this.artist,
    required this.artists,
    required this.album,
    required this.albumArtist,
    required this.genres,
    required this.languages,
    required this.track,
    required this.disc,
    required this.date,
    required this.duration,
    required this.loudness,
    required this.cover,
    required this.search,
    required this.sortKey,
    this.artistSort,
    this.albumSort,
    required this.added,
  });

  /// The same file as the song [id].
  Song identified({
    required int id,
    required int added,
    required Duration duration,
  }) => Song(
    id: id,
    audioId: audioId,
    path: path,
    size: size,
    modified: modified,
    title: title,
    artist: artist,
    artists: artists,
    album: album,
    albumArtist: albumArtist,
    genres: genres,
    languages: languages,
    track: track,
    disc: disc,
    date: date,
    duration: duration,
    loudness: loudness,
    cover: cover,
    search: search,
    sortKey: sortKey,
    artistSort: artistSort,
    albumSort: albumSort,
    added: added,
  );

  /// Stays the same whatever happens to the file.
  /// [unidentified] until the library knows which song it is.
  final int id;
  static const unidentified = 0;

  /// Identifies the audio, whatever the file is called and however it is tagged.
  final String audioId;
  final String path;

  final int size;
  final DateTime modified;

  /// Changes whenever the file may have changed.
  SongVersion get version => (path, size, modified);
  final String title;

  /// The `ARTIST` tag as written, for display.
  final String artist;

  /// Everyone on the song, for artist pages.
  final List<String> artists;
  final String album;
  final String albumArtist;
  final List<String> genres;
  final List<String> languages;
  final int track;
  final int disc;
  final String date;
  final Duration duration;
  final Loudness loudness;

  /// Identifies the picture.
  /// Null without one.
  final String? cover;
  bool get hasCover => cover != null;
  final String search;
  final String sortKey;

  /// The names to sort [artist] and [album] by, where the tags give one.
  final String? artistSort;
  final String? albumSort;

  /// When the app first saw the file, in milliseconds since the epoch.
  final int added;

  String get folder => p.dirname(path);

  /// Album identity: same name and same album artist.
  (String, String) get albumKey =>
      (album, albumArtist.isNotEmpty ? albumArtist : artist);
}

/// Maps a `LANGUAGE` tag value to the language code that picks CJK glyphs, or null when it says nothing about them.
String? languageCode(String tag) =>
    switch (tag.toLowerCase().split(RegExp('[-_]')).first) {
      'ja' || 'jpn' || 'japanese' || '日本語' => 'ja',
      'zh' || 'zho' || 'chi' || 'cmn' || 'yue' || 'chinese' || '中文' => 'zh',
      'ko' || 'kor' || 'korean' || '한국어' => 'ko',
      _ => null,
    };

final _year = RegExp(r'\d{4}');

/// The year a date tag starts with, which may be all it holds.
int? yearOf(String date) => switch (_year.matchAsPrefix(date)) {
  final match? => int.parse(match[0]!),
  null => null,
};
