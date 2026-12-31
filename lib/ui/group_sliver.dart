import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../artwork/covers.dart';
import '../library/song_group.dart';
import 'cover_box.dart';
import 'cover_grid.dart';
import 'group_row.dart';
import 'list_row.dart';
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
    Widget item(BuildContext context, int i, [double? side]) {
      final size = side ?? Sizes.listImage;
      covers.readAround(context, groups, i, (g) => g.face, side: size);
      final group = groups[i];
      final cover = CoverBox(
        group.face,
        size: size,
        radius: round
            ? size / 2
            : side == null
            ? Corner.small
            : Corner.medium,
      );
      final locale = songLocale(group.face);
      return side == null
          ? GroupRow(
              leading: cover,
              title: group.name,
              subtitle: subtitle(group),
              locale: locale,
              onTap: () => onTap(group),
            )
          : CoverTile(
              cover: cover,
              title: group.name,
              subtitle: subtitle(group),
              locale: locale,
              centered: round,
              onTap: () => onTap(group),
            );
    }

    return grid
        ? CoverGrid(itemCount: groups.length, itemBuilder: item)
        : SliverFixedExtentList.builder(
            itemExtent: ListRow.heightOf(context),
            itemCount: groups.length,
            itemBuilder: item,
          );
  }
}
