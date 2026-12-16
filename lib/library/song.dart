import 'package:path/path.dart' as p;

import 'search.dart';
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
    required this.gain,
    required this.cover,
    required this.search,
    required this.sortKey,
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
    // Japanese titles share the characters but are not read as pinyin.
    final chinese = !languages.any((l) => languageCode(l) == 'ja');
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
      gain: tags.gain,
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
        chinese: chinese,
      ),
      sortKey: sortKeyOf(title, chinese: chinese),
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
      gain: (j['gain']! as num).toDouble(),
      cover: j['cover'] as String?,
      search: j['search']! as String,
      sortKey: j['sort']! as String,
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
  final double gain;

  /// Identifies the picture. Null without one.
  final String? cover;
  bool get hasCover => cover != null;
  final String search;
  final String sortKey;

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
    'gain': gain,
    'cover': cover,
    'search': search,
    'sort': sortKey,
    'added': added,
  };

  static int _leading(String? text) =>
      int.tryParse(RegExp(r'^\d+').stringMatch(text ?? '') ?? '') ?? 0;
}

/// Sorts names the way their language reads them, with symbols and digits
/// before letters.
String sortKeyOf(String text, {bool chinese = true}) {
  final lines = searchKey([text], chinese: chinese).split('\n');
  return lines.length > 1 ? '${lines[1]} ${lines[0]}' : lines[0];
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
