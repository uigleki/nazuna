import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/collections.dart';
import '../data/stats.dart';
import '../library/library.dart';
import '../library/m3u.dart';
import '../library/search.dart';
import '../platform/platform.dart';
import 'cover_box.dart';
import 'drag_handle.dart';
import 'empty_state.dart';
import 'group_page.dart';
import 'group_row.dart';
import 'l10n.dart';
import 'messages.dart';
import 'page_opener.dart';
import 'panels.dart';
import 'playlist_menu.dart';
import 'tokens.dart';

/// The lists the app keeps by itself, and the ways to a new playlist.
class PlaylistShortcuts extends StatelessWidget {
  const PlaylistShortcuts({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<Library>();
    final collections = context.watch<Collections>();
    final open = PageOpener.of(context);
    final l10n = context.l10n;
    final favorites = [
      for (final id in collections.favorites) ?library.byId(id),
    ];
    final (:played, :skipped) = context.watch<PlayStats>().count(library.songs);
    final listed = math.min(played, GroupPage.statsLength);
    return SliverList.list(
      children: [
        GroupRow(
          leading: const CoverIcon(
            Icons.favorite_rounded,
            size: Sizes.listImage,
          ),
          title: l10n.favorites,
          subtitle: l10n.songCount(favorites.length),
          onTap: () => open(const GroupPage.favorites()),
        ),
        GroupRow(
          leading: const CoverIcon(
            Icons.history_rounded,
            size: Sizes.listImage,
          ),
          title: l10n.recentlyPlayed,
          subtitle: l10n.songCount(listed),
          onTap: () => open(const GroupPage.stats(StatsList.recent)),
        ),
        GroupRow(
          leading: const CoverIcon(
            Icons.trending_up_rounded,
            size: Sizes.listImage,
          ),
          title: l10n.mostPlayed,
          subtitle: l10n.songCount(listed),
          onTap: () => open(const GroupPage.stats(StatsList.most)),
        ),
        if (skipped > 0)
          GroupRow(
            leading: const CoverIcon(Icons.redo_rounded, size: Sizes.listImage),
            title: l10n.oftenSkipped,
            subtitle: l10n.songCount(skipped),
            onTap: () => open(const GroupPage.stats(StatsList.skipped)),
          ),
        GroupRow(
          leading: const CoverIcon(Icons.add_rounded, size: Sizes.listImage),
          title: l10n.newPlaylist,
          onTap: () async {
            final name = await askName(context, title: l10n.newPlaylist);
            if (name == null) return;
            open(GroupPage.playlist(collections.createPlaylist(name).id));
          },
        ),
        GroupRow(
          leading: const CoverIcon(
            Icons.file_open_rounded,
            size: Sizes.listImage,
          ),
          title: l10n.importPlaylist,
          onTap: () => _importPlaylist(context),
        ),
      ],
    );
  }
}

/// The user's own playlists, in the order they are dragged into.
class PlaylistsSliver extends StatelessWidget {
  const PlaylistsSliver({super.key});

  @override
  Widget build(BuildContext context) {
    final collections = context.watch<Collections>();
    return SliverReorderableList(
      itemCount: collections.playlists.length,
      onReorderItem: collections.movePlaylist,
      itemBuilder: (context, i) {
        final playlist = collections.playlists[i];
        return Material(
          key: ValueKey(playlist.id),
          type: MaterialType.transparency,
          child: _PlaylistRow(playlist, handle: DragHandle(index: i)),
        );
      },
    );
  }
}

/// The playlists whose name matches [query].
class FoundPlaylists extends StatelessWidget {
  const FoundPlaylists(this.query, {super.key});

  final String query;

  @override
  Widget build(BuildContext context) {
    final found = search(
      context.watch<Collections>().playlists,
      query,
      (playlist) => searchKey([playlist.name]),
    );
    if (found.isEmpty) return NoMatches(query);
    return SliverList.list(
      children: [for (final playlist in found) _PlaylistRow(playlist)],
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow(this.playlist, {this.handle});

  final Playlist playlist;

  /// What it is dragged by, where it can be.
  final Widget? handle;

  @override
  Widget build(BuildContext context) {
    final songs = context.watch<Library>().resolve(playlist.songs);
    return GroupRow(
      leading: CoverBox(songs.firstOrNull?.$2, size: Sizes.listImage),
      title: playlist.name,
      subtitle: context.l10n.songCount(songs.length),
      onTap: () => PageOpener.of(context)(GroupPage.playlist(playlist.id)),
      trailing: [
        PlaylistMenu(id: playlist.id),
        ?handle,
      ],
    );
  }
}

Future<void> _importPlaylist(BuildContext context) async {
  final l10n = context.l10n;
  final open = PageOpener.of(context);
  final library = context.read<Library>();
  final collections = context.read<Collections>();
  // A tiling desktop resizes the window for the dialog, which may switch the layout and unmount [context].
  final root = Navigator.of(context, rootNavigator: true).context;
  final PlaylistFile? file;
  try {
    file = await context.read<AppPlatform>().openPlaylist(l10n.importPlaylist);
  } on Exception catch (error) {
    if (root.mounted) {
      showMessage(root, l10n.importFailed(reasonOf(error)));
    }
    return;
  }
  if (file == null || !root.mounted) return;
  final name = file.name.isEmpty ? l10n.newPlaylist : file.name;
  final (:songs, :missing) = readM3u(
    file.text,
    library.songs,
    folder: file.folder,
  );
  if (songs.isEmpty) {
    showMessage(root, l10n.importedNothing(name));
    return;
  }
  final playlist = collections.createPlaylist(name, songs);
  showMessage(
    root,
    [
      l10n.importedPlaylist(name, songs.length),
      if (missing > 0) l10n.importMissing(missing),
    ].join('\n'),
  );
  open(GroupPage.playlist(playlist.id));
}
