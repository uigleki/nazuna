import 'package:path/path.dart' as p;

import '../model/song.dart';
import 'search.dart';
import 'sort.dart';
import 'tags/tags.dart';

/// Grows whenever the same file gives another song than before, so that those already in the library are read again.
const tagsVersion = 2;

/// The song a file holds, by its [tags].
Song songFromTags({
  required Tags tags,
  required String path,
  required int size,
  required DateTime modified,
}) {
  final languages = tags.list('LANGUAGE');
  final title = tags.first('TITLE') ?? p.basenameWithoutExtension(path);
  final names = tags.all('ARTIST').where((name) => name.trim().isNotEmpty);
  final artist = names.join(' / ');
  final artists = tags.list('ARTISTS');
  final album = tags.first('ALBUM') ?? '';
  final albumArtist = tags.first('ALBUMARTIST') ?? '';
  final genres = tags.list('GENRE');
  return Song(
    id: Song.unidentified,
    audioId: tags.audioId!,
    path: path,
    size: size,
    modified: modified,
    title: title,
    artist: artist,
    artists: {
      if (artists.isNotEmpty)
        ...artists
      else
        for (final name in names) name.trim(),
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

int _leading(String? text) =>
    int.tryParse(RegExp(r'^\d+').stringMatch(text ?? '') ?? '') ?? 0;
