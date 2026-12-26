import '../model/song.dart';
import 'sort.dart';

/// A named set of songs: an artist, an album, or a folder.
class SongGroup {
  SongGroup(this.name, this.songs, {String? sortName})
    : sortKey = sortKeyOf(sortName ?? name);

  final String name;
  final List<Song> songs;
  final String sortKey;

  /// The song whose cover stands for the group.
  Song get face =>
      songs.firstWhere((s) => s.hasCover, orElse: () => songs.first);
}
