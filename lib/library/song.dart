import 'package:path/path.dart' as p;

import 'loudness.dart';
import 'search.dart';
import 'sort.dart';
import 'tags.dart';

typedef SongVersion = (String path, int size, DateTime modified);

/// A file to look for in the library.
typedef OpenedFile = ({String name, bool Function(Song song) matches});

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

  factory Song.fromTags({
    required Tags tags,
    required String path,
    required int size,
    required DateTime modified,
  }) {
    final languages = tags.list('LANGUAGE');
    final title = tags.first('TITLE') ?? p.basenameWithoutExtension(path);
    final artist = tags.all('ARTIST').join(' / ');
    final artists = tags.list('ARTISTS');
    final album = tags.first('ALBUM') ?? '';
    final albumArtist = tags.first('ALBUMARTIST') ?? '';
    final genres = tags.list('GENRE');
    return Song(
      id: unidentified,
      audioId: tags.audioId!,
      path: path,
      size: size,
      modified: modified,
      title: title,
      artist: artist,
      artists: {
        if (artists.isNotEmpty) ...artists else if (artist.isNotEmpty) artist,
      }.toList(),
      album: album,
      albumArtist: albumArtist,
      genres: genres.toSet().toList(),
      languages: languages,
      track: _leading(tags.first('TRACKNUMBER')),
      disc: _leading(tags.first('DISCNUMBER')),
      date: tags.first('DATE') ?? '',
      duration: Duration(milliseconds: tags.duration.inMilliseconds),
      loudness: tags.loudness,
      cover: tags.pictureId,
      search: searchKey(
        {
          title,
          artist,
          ...artists,
          album,
          albumArtist,
          ...genres,
        }.where((f) => f.isNotEmpty),
      ),
      sortKey: sortKeyOf(tags.first('TITLESORT') ?? title),
      artistSort: tags.first('ARTISTSORT'),
      albumSort: tags.first('ALBUMSORT'),
      added: 0,
    );
  }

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

  static int _leading(String? text) =>
      int.tryParse(RegExp(r'^\d+').stringMatch(text ?? '') ?? '') ?? 0;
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
