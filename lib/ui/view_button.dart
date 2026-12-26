import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/settings.dart';
import 'l10n.dart';
import 'menu.dart';
import 'panels.dart';
import 'player/sheet_layout.dart';
import 'tokens.dart';

/// How a section is sorted and laid out.
class ViewButton extends StatelessWidget {
  const ViewButton({super.key, required this.section});

  final Section section;

  /// Whether [section] can be shown in more than one way.
  static bool applies(Section section) => section != Section.playlists;

  @override
  Widget build(BuildContext context) {
    if (!isDesktop(context)) {
      return IconButton(
        tooltip: context.l10n.sortAndLayout,
        icon: const Icon(Icons.sort_rounded),
        onPressed: () =>
            showPanel<void>(context, (_) => _ViewPanel(section: section)),
      );
    }
    final settings = context.read<Settings>();
    final l10n = context.l10n;
    return MenuButton(
      tooltip: l10n.sortAndLayout,
      icon: Icons.sort_rounded,
      items: [
        for (final sort in _sorts(section, settings, l10n))
          MenuAction.choice(
            sort.label,
            sort.choose,
            group: l10n.sort,
            checked: sort.current,
          ),
        for (final (grid, label) in [
          (false, l10n.layoutList),
          (true, l10n.layoutGrid),
        ])
          MenuAction.choice(
            label,
            () => settings.setGrid(section, grid),
            group: l10n.layout,
            checked: grid == settings.isGrid(section),
          ),
      ],
    );
  }
}

typedef _Sort = ({String label, bool current, VoidCallback choose});

/// The ways to sort [section], none for playlists, whose order is the user's own.
List<_Sort> _sorts(Section section, Settings settings, AppLocalizations l10n) {
  List<_Sort> all<T>(
    List<T> sorts,
    T current,
    String Function(T) label,
    void Function(T) choose,
  ) => [
    for (final sort in sorts)
      (
        label: label(sort),
        current: sort == current,
        choose: () => choose(sort),
      ),
  ];
  return switch (section) {
    Section.songs => all(
      SongSort.values,
      settings.sort,
      (sort) => sort.label(l10n),
      (sort) => settings.sort = sort,
    ),
    Section.albums => all(
      AlbumSort.values,
      settings.albumSort,
      (sort) => sort.label(l10n),
      (sort) => settings.albumSort = sort,
    ),
    Section.artists || Section.genres || Section.folders => all(
      GroupSort.values,
      settings.groupSort(section),
      (sort) => sort.label(l10n),
      (sort) => settings.setGroupSort(section, sort),
    ),
    Section.playlists => const [],
  };
}

/// The choices of a [ViewButton] in a sheet, which stays open so that both can be changed.
class _ViewPanel extends StatelessWidget {
  const _ViewPanel({required this.section});

  final Section section;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<Settings>();
    final l10n = context.l10n;
    final inset = panelInset(context);
    Widget title(String text) => Padding(
      padding: EdgeInsets.fromLTRB(inset, 0, inset, Space.s),
      child: Text(
        text,
        style: context.text.titleSmall!.copyWith(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final sorts = _sorts(section, settings, l10n);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title(l10n.sort),
            RadioGroup<int>(
              groupValue: sorts.indexWhere((sort) => sort.current),
              onChanged: (i) => sorts[i!].choose(),
              child: Column(
                children: [
                  for (final (i, sort) in sorts.indexed)
                    RadioListTile<int>(value: i, title: Text(sort.label)),
                ],
              ),
            ),
            const SizedBox(height: Space.l),
            title(l10n.layout),
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: inset),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.view_list_rounded),
                    label: Text(l10n.layoutList),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.grid_view_rounded),
                    label: Text(l10n.layoutGrid),
                  ),
                ],
                selected: {settings.isGrid(section)},
                onSelectionChanged: (grid) =>
                    settings.setGrid(section, grid.single),
              ),
            ),
          ],
        );
      },
    );
  }
}
