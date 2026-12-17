import 'package:path/path.dart' as p;

import 'loudness.dart';
import 'search.dart';
import 'sort.dart';
import 'tags.dart';

class Song {
  Song({
    required this.id,
    required this.path,
    required this.signature,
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
    required String signature,
    required int added,
  }) {
    final languages = tags.list('LANGUAGE');
    final title = tags.first('TITLE') ?? p.basenameWithoutExtension(path);
    final artist = tags.all('ARTIST').join(' / ');
    final artists = tags.list('ARTISTS');
    final album = tags.first('ALBUM') ?? '';
    final albumArtist = tags.first('ALBUMARTIST') ?? '';
    final genres = tags.list('GENRE');
    return Song(
      id: tags.audioId!,
      path: path,
      signature: signature,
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
      duration: tags.duration,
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
      added: added,
    );
  }

  factory Song.fromJson(Map<String, Object?> j) {
    List<String> strings(String key) =>
        (j[key] as List? ?? const []).cast<String>();
    return Song(
      id: j['id']! as String,
      path: j['path']! as String,
      signature: j['sig']! as String,
      title: j['title']! as String,
      artist: j['artist']! as String,
      artists: strings('artists'),
      album: j['album']! as String,
      albumArtist: j['albumArtist']! as String,
      genres: strings('genres'),
      languages: strings('languages'),
      track: j['track']! as int,
      disc: j['disc']! as int,
      date: j['date']! as String,
      duration: Duration(microseconds: j['duration']! as int),
      loudness: Loudness.fromJson(j['loudness']! as List<Object?>),
      cover: j['cover'] as String?,
      search: j['search']! as String,
      sortKey: j['sortKey']! as String,
      artistSort: j['artistSort'] as String?,
      albumSort: j['albumSort'] as String?,
      added: j['added']! as int,
    );
  }

  /// Identifies the audio, whatever the file is called and however it is
  /// tagged.
  final String id;
  final String path;

  /// Changes whenever the file may have changed.
  final String signature;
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

  /// Identifies the picture. Null without one.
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

  Map<String, Object?> toJson() => {
    'id': id,
    'path': path,
    'sig': signature,
    'title': title,
    'artist': artist,
    'artists': artists,
    'album': album,
    'albumArtist': albumArtist,
    'genres': genres,
    'languages': languages,
    'track': track,
    'disc': disc,
    'date': date,
    'duration': duration.inMicroseconds,
    'loudness': loudness.toJson(),
    'cover': cover,
    'search': search,
    'sortKey': sortKey,
    'artistSort': artistSort,
    'albumSort': albumSort,
    'added': added,
  };

  static int _leading(String? text) =>
      int.tryParse(RegExp(r'^\d+').stringMatch(text ?? '') ?? '') ?? 0;
}

/// Maps a `LANGUAGE` tag value to the language code that picks CJK glyphs, or
/// null when it says nothing about them.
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
