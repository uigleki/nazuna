import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../artwork/covers.dart';
import '../library/song_group.dart';
import 'cover_box.dart';
import 'cover_grid.dart';
import 'group_row.dart';
import 'song_row.dart';
import 'theme.dart';
import 'tokens.dart';

/// Artists, albums, folders, or genres, as a list or a grid.
class GroupSliver extends StatelessWidget {
  const GroupSliver({
    super.key,
    required this.groups,
    required this.subtitle,
    required this.onTap,
    this.round = false,
    this.grid = false,
  });

  final List<SongGroup> groups;
  final String Function(SongGroup) subtitle;
  final void Function(SongGroup) onTap;
  final bool round;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final covers = context.read<Covers>();
    if (grid) {
      return CoverGrid(
        itemCount: groups.length,
        itemBuilder: (context, i, side) {
          covers.readAround(context, groups, i, (g) => g.face, side: side);
          final group = groups[i];
          return CoverTile(
            cover: CoverBox(
              group.face,
              size: side,
              radius: round ? side / 2 : Corner.medium,
            ),
            title: group.name,
            subtitle: subtitle(group),
            locale: songLocale(group.face),
            centered: round,
            onTap: () => onTap(group),
          );
        },
      );
    }
    return SliverFixedExtentList.builder(
      itemExtent: SongRow.heightOf(context),
      itemCount: groups.length,
      itemBuilder: (context, i) {
        covers.readAround(
          context,
          groups,
          i,
          (g) => g.face,
          side: Sizes.listImage,
        );
        final group = groups[i];
        return GroupRow(
          leading: CoverBox(
            group.face,
            size: Sizes.listImage,
            radius: round ? Sizes.listImage / 2 : Corner.small,
          ),
          title: group.name,
          subtitle: subtitle(group),
          locale: songLocale(group.face),
          onTap: () => onTap(group),
        );
      },
    );
  }
}
