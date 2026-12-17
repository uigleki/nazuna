import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../data/settings.dart';
import '../library/library.dart';
import '../library/m3u.dart';
import '../library/search.dart';
import '../library/song.dart';
import '../library/sort.dart';
import '../platform/platform.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'jump_bar.dart';
import 'l10n.dart';
import 'pages.dart';
import 'selection.dart';
import 'song_actions.dart';
import 'song_list.dart';
import 'theme.dart';

/// The body of one section, scrolled independently of the others.
class SectionView extends StatefulWidget {
  const SectionView({
    super.key,
    required this.section,
    required this.query,
    required this.bottom,
  });

  final Section section;
  final ValueNotifier<String> query;

  /// Space to leave for what floats above the list.
  final double bottom;

  @override
  State<SectionView> createState() => _SectionViewState();
}

class _SectionViewState extends State<SectionView>
    with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = context.app;
    return ListenableBuilder(
      listenable: Listenable.merge([
        app.library,
        app.settings,
        widget.query,
        if (widget.section == Section.playlists) ...[
          app.collections,
          app.stats,
        ],
      ]),
      builder: (context, _) {
        final library = app.library;
        if (widget.section != Section.playlists) {
          if (!library.ready && library.songs.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (library.songs.isEmpty) return EmptyLibrary(app: app);
        }
        final list = JumpBar(
          controller: _scroll,
          bottom: widget.bottom,
          letter: _letter(app),
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              ..._slivers(context, app),
              SliverPadding(padding: EdgeInsets.only(bottom: widget.bottom)),
            ],
          ),
        );
        if (widget.section != Section.songs) return list;
        return SelectableSongs(songs: _songs(app), child: list);
      },
    );
  }

  String Function(double fraction)? _letter(App app) {
    final library = app.library;
    if (_searching) return null;
    final keys = switch (widget.section) {
      Section.songs => sortSongs(library.songs, app.settings.sort).keys,
      Section.artists => [for (final g in library.artists) g.sortKey],
      Section.albums => sortAlbums(library.albums, app.settings.albumSort).keys,
      Section.folders => [for (final g in library.folders) g.sortKey],
      _ => null,
    };
    if (keys == null || keys.isEmpty) return null;
    final years =
        widget.section == Section.albums &&
        app.settings.albumSort == AlbumSort.year;
    return (fraction) {
      final key =
          keys[(fraction * keys.length).floor().clamp(0, keys.length - 1)];
      return years ? key : letterOf(key);
    };
  }

  bool get _searching => widget.query.value.trim().isNotEmpty;

  List<SongGroup> _groups(
    List<SongGroup> groups, {
    String Function(SongGroup)? also,
  }) => searchGroups(groups, widget.query.value, also: also);

  List<Song> _songs(App app) {
    final query = widget.query.value;
    return query.trim().isEmpty
        ? sortSongs(app.library.songs, app.settings.sort).songs
        : searchSongs(app.library.songs, query);
  }

  List<Widget> _slivers(BuildContext context, App app) {
    final library = app.library;
    final open = PageOpener.of(context);
    final l10n = context.l10n;
    switch (widget.section) {
      case Section.songs:
        final songs = _songs(app);
        if (songs.isEmpty) return _noMatches(context);
        return [SongSliver(songs: songs, isLibrary: !_searching)];
      case Section.artists:
        final groups = _groups(library.artists);
        if (groups.isEmpty) return _noMatches(context);
        return [
          _GroupSliver(
            groups: groups,
            subtitle: (g) => l10n.songCount(g.songs.length),
            round: true,
            onTap: (g) => open(GroupPage.artist(g.name)),
          ),
        ];
      case Section.albums:
        final groups = _groups(
          sortAlbums(library.albums, app.settings.albumSort).albums,
          also: (g) => g.songs.first.albumKey.$2,
        );
        if (groups.isEmpty) return _noMatches(context);
        return [
          _AlbumGrid(
            groups: groups,
            onTap: (g) => open(GroupPage.album(g.songs.first.albumKey)),
          ),
        ];
      case Section.folders:
        final groups = _groups(
          library.folders,
          also: (g) => p.dirname(g.songs.first.folder),
        );
        if (groups.isEmpty) return _noMatches(context);
        return [
          _GroupSliver(
            groups: groups,
            subtitle: (g) =>
                '${l10n.songCount(g.songs.length)} · '
                '${p.dirname(g.songs.first.folder)}',
            icon: Icons.folder_rounded,
            onTap: (g) => open(GroupPage.folder(g.songs.first.folder)),
          ),
        ];
      case Section.playlists:
        return _searching
            ? _foundPlaylists(context, app)
            : _playlists(context, app);
    }
  }

  Future<void> _import(BuildContext context, App app) async {
    final l10n = context.l10n;
    final open = PageOpener.of(context);
    final PlaylistFile? file;
    try {
      file = await app.platform.openPlaylist();
    } on Exception catch (error) {
      if (context.mounted) {
        showMessage(context, l10n.importFailed(reasonOf(error)));
      }
      return;
    }
    if (file == null || !context.mounted) return;
    final name = file.name.isEmpty ? l10n.newPlaylist : file.name;
    final (:songs, :missing) = readM3u(
      file.text,
      app.library.songs,
      folder: file.folder,
    );
    if (songs.isEmpty) {
      showMessage(context, l10n.importedNothing(name));
      return;
    }
    final playlist = app.collections.createPlaylist(name, songs);
    showMessage(
      context,
      [
        l10n.importedPlaylist(name, songs.length),
        if (missing > 0) l10n.importMissing(missing),
      ].join('\n'),
    );
    open(GroupPage.playlist(playlist.id));
  }

  List<Widget> _noMatches(BuildContext context) => [
    SliverFillRemaining(
      hasScrollBody: false,
      child: EmptyState(
        icon: Icons.search_off_rounded,
        title: context.l10n.noMatches,
        text: context.l10n.noMatchesText(widget.query.value),
      ),
    ),
  ];

  List<Widget> _foundPlaylists(BuildContext context, App app) {
    final open = PageOpener.of(context);
    final found = search(
      app.collections.playlists,
      widget.query.value,
      (playlist) => searchKey([playlist.name]),
    );
    if (found.isEmpty) return _noMatches(context);
    return [
      SliverList.list(
        children: [
          for (final playlist in found)
            if (resolveAll(app.library, playlist.songs) case final songs)
              _GroupRow(
                leading: CoverBox(
                  songs.firstOrNull?.$2,
                  covers: app.covers,
                  size: 50,
                ),
                title: playlist.name,
                subtitle: context.l10n.songCount(songs.length),
                onTap: () => open(GroupPage.playlist(playlist.id)),
                trailing: PlaylistMenu(id: playlist.id),
              ),
        ],
      ),
    ];
  }

  List<Widget> _playlists(BuildContext context, App app) {
    final collections = app.collections;
    final colors = Theme.of(context).colorScheme;
    final open = PageOpener.of(context);
    final l10n = context.l10n;
    final favorites = resolveAll(app.library, collections.favorites);
    Widget icon(IconData icon) => Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: colors.onPrimaryContainer),
    );
    return [
      SliverList.list(
        children: [
          _GroupRow(
            leading: icon(Icons.favorite_rounded),
            title: l10n.favorites,
            subtitle: l10n.songCount(favorites.length),
            onTap: () => open(const GroupPage.favorites()),
          ),
          _GroupRow(
            leading: icon(Icons.history_rounded),
            title: l10n.recentlyPlayed,
            subtitle: l10n.songCount(GroupPage.recent(app).length),
            onTap: () => open(const GroupPage.stats(StatsList.recent)),
          ),
          _GroupRow(
            leading: icon(Icons.trending_up_rounded),
            title: l10n.mostPlayed,
            subtitle: l10n.songCount(GroupPage.most(app).length),
            onTap: () => open(const GroupPage.stats(StatsList.most)),
          ),
          if (app.stats.skippedOften(app.library.songs) case final skipped
              when skipped.isNotEmpty)
            _GroupRow(
              leading: icon(Icons.redo_rounded),
              title: l10n.oftenSkipped,
              subtitle: l10n.songCount(skipped.length),
              onTap: () => open(const GroupPage.stats(StatsList.skipped)),
            ),
          _GroupRow(
            leading: icon(Icons.add_rounded),
            title: l10n.newPlaylist,
            onTap: () async {
              final name = await askName(context, title: l10n.newPlaylist);
              if (name == null) return;
              open(GroupPage.playlist(collections.createPlaylist(name).id));
            },
          ),
          _GroupRow(
            leading: icon(Icons.file_open_rounded),
            title: l10n.importPlaylist,
            onTap: () => _import(context, app),
          ),
        ],
      ),
      SliverReorderableList(
        itemCount: collections.playlists.length,
        onReorderItem: collections.movePlaylist,
        itemBuilder: (context, i) {
          final playlist = collections.playlists[i];
          final songs = resolveAll(app.library, playlist.songs);
          return Material(
            key: ValueKey(playlist.id),
            type: MaterialType.transparency,
            child: _GroupRow(
              leading: CoverBox(
                songs.firstOrNull?.$2,
                covers: app.covers,
                size: 50,
              ),
              title: playlist.name,
              subtitle: l10n.songCount(songs.length),
              onTap: () => open(GroupPage.playlist(playlist.id)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PlaylistMenu(id: playlist.id),
                  ReorderableDragStartListener(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 14, 12),
                      child: Icon(
                        Icons.drag_handle_rounded,
                        semanticLabel: l10n.reorder,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ];
  }
}

/// Albums in order, with what each was sorted by unless that was the date
/// it was added.
typedef SortedAlbums = ({List<SongGroup> albums, List<String>? keys});

final _sortedAlbums = Expando<Map<AlbumSort, SortedAlbums>>();

SortedAlbums sortAlbums(List<SongGroup> albums, AlbumSort sort) =>
    (_sortedAlbums[albums] ??= {})[sort] ??= switch (sort) {
      AlbumSort.title => (
        albums: albums,
        keys: [for (final g in albums) g.sortKey],
      ),
      AlbumSort.artist => () {
        final keys = {
          for (final g in albums) g: sortKeyOf(g.songs.first.albumKey.$2),
        };
        final out = _stable(albums, (a, b) => keys[a]!.compareTo(keys[b]!));
        return (albums: out, keys: [for (final g in out) keys[g]!]);
      }(),
      AlbumSort.year => () {
        int? year(SongGroup g) => yearOf(g.songs.first.date);
        // The newest first, and those without a year last.
        final out = _stable(
          albums,
          (a, b) => (year(b) ?? -1).compareTo(year(a) ?? -1),
        );
        return (albums: out, keys: [for (final g in out) '${year(g) ?? '#'}']);
      }(),
      AlbumSort.added => () {
        int added(SongGroup g) =>
            g.songs.fold(0, (latest, s) => s.added > latest ? s.added : latest);
        return (
          albums: _stable(albums, (a, b) => added(b).compareTo(added(a))),
          keys: null,
        );
      }(),
    };

/// Songs in order, with the key each was sorted by unless that was the date.
typedef SortedSongs = ({List<Song> songs, List<String>? keys});

final _sorted = Expando<Map<SongSort, SortedSongs>>();

/// Sorted copies are kept for as long as the library list itself.
SortedSongs sortSongs(List<Song> songs, SongSort sort) =>
    (_sorted[songs] ??= {})[sort] ??= switch (sort) {
      SongSort.title => (
        songs: songs,
        keys: [for (final s in songs) s.sortKey],
      ),
      SongSort.artist => () {
        final names = <String, String?>{};
        for (final s in songs) {
          names[s.artist] ??= s.artistSort;
        }
        final keys = {
          for (final MapEntry(key: artist, value: name) in names.entries)
            artist: sortKeyOf(name ?? artist),
        };
        final out = _stable(
          songs,
          (a, b) => keys[a.artist]!.compareTo(keys[b.artist]!),
        );
        return (songs: out, keys: [for (final s in out) keys[s.artist]!]);
      }(),
      SongSort.added => (
        songs: _stable(songs, (a, b) => b.added.compareTo(a.added)),
        keys: null,
      ),
    };

/// Keeps title order among equals.
List<T> _stable<T extends Object>(List<T> items, int Function(T, T) compare) {
  final at = {for (final (i, s) in items.indexed) s: i};
  return List.of(items)..sort((a, b) {
    final order = compare(a, b);
    return order != 0 ? order : at[a]! - at[b]!;
  });
}

class _GroupSliver extends StatelessWidget {
  const _GroupSliver({
    required this.groups,
    required this.subtitle,
    required this.onTap,
    this.round = false,
    this.icon,
  });

  final List<SongGroup> groups;
  final String Function(SongGroup) subtitle;
  final void Function(SongGroup) onTap;
  final bool round;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SliverFixedExtentList.builder(
      itemExtent: SongRow.height,
      itemCount: groups.length,
      itemBuilder: (context, i) {
        final group = groups[i];
        return _GroupRow(
          leading: icon == null
              ? CoverBox(
                  group.face,
                  covers: context.app.covers,
                  size: 50,
                  radius: round ? 25 : 10,
                )
              : Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: colors.onSecondaryContainer),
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

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.locale,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Locale? locale;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: SongRow.height,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      locale: locale,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    ),
  );
}

class _AlbumGrid extends StatelessWidget {
  const _AlbumGrid({required this.groups, required this.onTap});

  final List<SongGroup> groups;
  final void Function(SongGroup) onTap;

  @override
  Widget build(BuildContext context) {
    const gap = 16.0;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: gap),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.crossAxisExtent;
          final columns = (width / 190).ceil().clamp(2, 12);
          final side = (width - gap * (columns - 1)) / columns;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: gap,
              mainAxisSpacing: 8,
              mainAxisExtent: side + 56,
            ),
            itemCount: groups.length,
            itemBuilder: (context, i) {
              final group = groups[i];
              final locale = songLocale(group.face);
              return InkWell(
                onTap: () => onTap(group),
                borderRadius: BorderRadius.circular(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CoverBox(
                      group.face,
                      covers: context.app.covers,
                      size: side,
                      radius: 18,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      group.name,
                      locale: locale,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      group.songs.first.albumKey.$2,
                      locale: locale,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class EmptyLibrary extends StatelessWidget {
  const EmptyLibrary({super.key, required this.app});

  final App app;

  @override
  Widget build(BuildContext context) {
    final platform = app.platform;
    final l10n = context.l10n;
    if (app.library.error is NoPermission && platform is AndroidPlatform) {
      return EmptyState(
        icon: Icons.library_music_rounded,
        title: l10n.permissionTitle,
        text: l10n.permissionText,
        action: FilledButton(
          onPressed: platform.askPermission,
          child: Text(l10n.allowAccess),
        ),
      );
    }
    if (platform is LinuxPlatform) {
      return EmptyState(
        icon: Icons.library_music_rounded,
        title: l10n.noMusicYet,
        text: l10n.noMusicInFolders(platform.folders.join(', ')),
        action: FilledButton(
          onPressed: () async {
            final folder = await platform.pickFolder();
            if (folder == null) return;
            app.settings.setFolders([...platform.folders, folder]);
            app.library.rescanSoon();
          },
          child: Text(l10n.addFolder),
        ),
      );
    }
    return EmptyState(
      icon: Icons.library_music_rounded,
      title: l10n.noMusicYet,
      text: l10n.noMusicOnDevice,
    );
  }
}
