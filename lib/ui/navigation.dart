import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/collections.dart';
import '../data/settings.dart';
import 'above_player.dart';
import 'accent.dart';
import 'group_page.dart';
import 'home.dart';
import 'l10n.dart';
import 'settings/settings_page.dart';
import 'tokens.dart';

const _sectionIcons = {
  Section.songs: Icons.music_note_rounded,
  Section.artists: Icons.person_rounded,
  Section.albums: Icons.album_rounded,
  Section.folders: Icons.folder_rounded,
  Section.playlists: Icons.queue_music_rounded,
  Section.genres: Icons.sell_rounded,
};

/// Whether the sections are in a [SectionRail], as Material 3 has it for a window of medium width.
bool hasRail(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return WindowClass.of(size.width) == WindowClass.medium &&
      size.height >= compactHeight;
}

/// The navigation of a window of medium width, which stays while pages change beside it.
class SectionRail extends StatelessWidget {
  const SectionRail({
    super.key,
    required this.home,
    required this.onSection,
    required this.onOpen,
  });

  final HomeController home;
  final ValueChanged<Section> onSection;
  final void Function(Object id, Widget page) onOpen;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<Settings>();
    return ListenableBuilder(
      listenable: Listenable.merge([settings, home.section]),
      builder: (context, _) {
        final sections = settings.visibleSections;
        final selected = sections.indexOf(home.section.value);
        return Accent(
          child: NavigationRail(
            labelType: NavigationRailLabelType.all,
            scrollable: true,
            destinations: [
              for (final section in sections)
                NavigationRailDestination(
                  icon: Icon(_sectionIcons[section]),
                  label: Text(section.label(context.l10n)),
                ),
            ],
            selectedIndex: selected < 0 ? null : selected,
            onDestinationSelected: (i) => onSection(sections[i]),
            trailingAtBottom: true,
            trailing: Padding(
              padding: EdgeInsets.only(bottom: bottomInset(context)),
              child: IconButton(
                tooltip: context.l10n.settings,
                onPressed: () => onOpen('settings', const SettingsPage()),
                icon: const Icon(Icons.settings_rounded),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The desktop's navigation, Material 3's standard navigation drawer, which stays while pages change beside it.
class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.home,
    required this.onSection,
    required this.onOpen,
  });

  final HomeController home;
  final ValueChanged<Section> onSection;
  final void Function(Object id, Widget page) onOpen;

  /// Flutter's width of a Material drawer.
  static const width = 304.0;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<Settings>();
    final collections = context.read<Collections>();
    return SizedBox(
      width: width,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          settings,
          collections,
          home.section,
          home.page,
        ]),
        builder: (context, _) {
          final sections = settings.visibleSections;
          final playlists = collections.playlists;
          final shown = home.page.value ?? home.section.value;
          final destinations =
              <({Object id, IconData icon, String label, VoidCallback open})>[
                for (final section in sections)
                  (
                    id: section,
                    icon: _sectionIcons[section]!,
                    label: section.label(context.l10n),
                    open: () => onSection(section),
                  ),
                (
                  id: 'favorites',
                  icon: Icons.favorite_rounded,
                  label: context.l10n.favorites,
                  open: () => onOpen('favorites', const GroupPage.favorites()),
                ),
                for (final playlist in playlists)
                  (
                    id: playlist.id,
                    icon: Icons.queue_music_rounded,
                    label: playlist.name,
                    open: () =>
                        onOpen(playlist.id, GroupPage.playlist(playlist.id)),
                  ),
                (
                  id: 'settings',
                  icon: Icons.settings_rounded,
                  label: context.l10n.settings,
                  open: () => onOpen('settings', const SettingsPage()),
                ),
              ];
          final selected = destinations.indexWhere((d) => d.id == shown);
          NavigationDrawerDestination destination(int i) =>
              NavigationDrawerDestination(
                icon: Icon(destinations[i].icon),
                label: Flexible(
                  child: Text(
                    destinations[i].label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              );
          return Accent(
            child: NavigationDrawer(
              selectedIndex: selected < 0 ? null : selected,
              onDestinationSelected: (i) => destinations[i].open(),
              header: const SizedBox(height: Space.l),
              children: [
                for (var i = 0; i < sections.length; i++) destination(i),
                const Divider(indent: _dividerInset, endIndent: _dividerInset),
                for (var i = sections.length; i < destinations.length - 1; i++)
                  destination(i),
                const Divider(indent: _dividerInset, endIndent: _dividerInset),
                destination(destinations.length - 1),
                SizedBox(height: bottomInset(context)),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Where the drawer's labels start.
  static const _dividerInset = Space.xxl - Space.xs;
}
