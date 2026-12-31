import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../artwork/covers.dart';
import '../model/song.dart';
import '../playback/player.dart';
import 'cover_grid.dart';
import 'list_row.dart';
import 'song_row.dart';
import 'tokens.dart';

/// A sliver of songs that plays from the tapped one.
class SongSliver extends StatelessWidget {
  const SongSliver({
    super.key,
    required this.songs,
    this.isLibrary = false,
    this.grid = false,
  });

  final List<Song> songs;
  final bool isLibrary;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final covers = context.read<Covers>();
    Widget item(BuildContext context, int i, [double? side]) {
      covers.readAround(
        context,
        songs,
        i,
        (song) => song,
        side: side ?? Sizes.listImage,
      );
      return SongRow(
        song: songs[i],
        index: i,
        side: side,
        onTap: () => player.playSongs(songs, start: i, isLibrary: isLibrary),
      );
    }

    return grid
        ? CoverGrid(itemCount: songs.length, itemBuilder: item)
        : SliverFixedExtentList.builder(
            itemExtent: ListRow.heightOf(context),
            itemCount: songs.length,
            itemBuilder: item,
          );
  }
}
