import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../data/collections.dart';
import '../data/settings.dart';
import '../library/library.dart';
import '../library/m3u.dart';
import '../library/search.dart';
import '../library/song.dart';
import '../library/sort.dart';
import '../platform/platform.dart';
import 'accent.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'drag_handle.dart';
import 'jump_bar.dart';
import 'folder_tree.dart';
import 'l10n.dart';
import 'pages.dart';
import 'selection.dart';
import 'song_actions.dart';
import 'song_list.dart';
import 'theme.dart';
import 'tokens.dart';

/// The body of one section, scrolled independently of the others.
class SectionView extends StatefulWidget {
  const SectionView({super.key, required this.section, required this.query});

  final Section section;
  final ValueNotifier<String> query;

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
            return const Center(
              child: Accent(child: CircularProgressIndicator()),
            );
          }
          if (library.songs.isEmpty) return EmptyLibrary(app: app);
        }
        final songs = widget.section == Section.songs
            ? _songs(app)
            : const <Song>[];
        final list = JumpBar(
          colors: () => app.artwork.colors,
          controller: _scroll,
          bottom: bottomInset(context),
          letter: _letter(app),
          child: CustomScrollView(
            key: _searching ? null : PageStorageKey(widget.section),
            controller: _scroll,
            slivers: [..._slivers(context, app, songs), const SongsEnd()],
          ),
        );
        if (widget.section != Section.songs) return list;
        return SelectableSongs(songs: songs, child: list);
      },
    );
  }

  String Function(double fraction)? _letter(App app) {
    final library = app.library;
    if (_searching) return null;
    final keys = switch (widget.section) {
      Section.songs => sortSongs(library.songs, app.settings.sort).keys,
      Section.albums => sortAlbums(library.albums, app.settings.albumSort).keys,
      Section.artists => _keys(library.artists),
      Section.folders => _keys(library.folders),
      Section.genres => _keys(library.genres),
      Section.playlists => null,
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

  GroupSort get _groupSort => context.app.settings.groupSort(widget.section);

  List<String>? _keys(List<SongGroup> groups) => switch (_groupSort) {
    GroupSort.name => [for (final g in groups) g.sortKey],
    GroupSort.songs => null,
  };

  bool get _searching => widget.query.value.trim().isNotEmpty;

  List<Song> _songs(App app) {
    final query = widget.query.value;
    return query.trim().isEmpty
        ? sortSongs(app.library.songs, app.settings.sort).songs
        : searchSongs(app.library.songs, query);
  }

  List<Widget> _slivers(BuildContext context, App app, List<Song> songs) {
    final library = app.library;
    final open = PageOpener.of(context);
    final l10n = context.l10n;
    final grid = app.settings.isGrid(widget.section);
    List<Widget> sliver(
      List<SongGroup> groups, {
      required Widget Function(SongGroup) page,
      String Function(SongGroup)? subtitle,
      String Function(SongGroup)? also,
      bool round = false,
    }) {
      final found = searchGroups(groups, widget.query.value, also: also);
      if (found.isEmpty) return _noMatches(context);
      return [
        _GroupSliver(
          groups: found,
          subtitle: subtitle ?? (g) => l10n.songCount(g.songs.length),
          round: round,
          grid: grid,
          onTap: (g) => open(page(g)),
        ),
      ];
    }

    switch (widget.section) {
      case Section.songs:
        if (songs.isEmpty) return _noMatches(context);
        return [SongSliver(songs: songs, isLibrary: !_searching, grid: grid)];
      case Section.artists:
        return sliver(
          sortGroups(library.artists, _groupSort),
          round: true,
          page: (g) => GroupPage.artist(g.name),
        );
      case Section.albums:
        String artist(SongGroup g) => g.songs.first.albumKey.$2;
        return sliver(
          sortAlbums(library.albums, app.settings.albumSort).albums,
          subtitle: artist,
          also: artist,
          page: (g) => GroupPage.album(g.songs.first.albumKey),
        );
      case Section.folders:
        String parent(SongGroup g) => p.dirname(g.songs.first.folder);
        return sliver(
          sortGroups(library.folders, _groupSort),
          subtitle: (g) =>
              '${l10n.songCount(g.songs.length)} · '
              '${shortPath(parent(g), l10n)}',
          also: parent,
          page: (g) => GroupPage.folder(g.songs.first.folder),
        );
      case Section.genres:
        if (library.genres.isEmpty && !_searching) {
          return [
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.sell_rounded,
                title: l10n.nothingHereYet,
                text: l10n.genresEmpty,
              ),
            ),
          ];
        }
        return sliver(
          sortGroups(library.genres, _groupSort),
          page: (g) => GroupPage.genre(g.name),
        );
      case Section.playlists:
        return _searching
            ? _foundPlaylists(context, app)
            : _playlists(context, app);
    }
  }

  Future<void> _import(BuildContext context, App app) async {
    final l10n = context.l10n;
    final open = PageOpener.of(context);
    // A tiling desktop resizes the window for the dialog, which may switch the layout and unmount [context].
    final root = Navigator.of(context, rootNavigator: true).context;
    final PlaylistFile? file;
    try {
      file = await app.platform.openPlaylist(l10n.importPlaylist);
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
      app.library.songs,
      folder: file.folder,
    );
    if (songs.isEmpty) {
      showMessage(root, l10n.importedNothing(name));
      return;
    }
    final playlist = app.collections.createPlaylist(name, songs);
    showMessage(
      root,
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
    final found = search(
      app.collections.playlists,
      widget.query.value,
      (playlist) => searchKey([playlist.name]),
    );
    if (found.isEmpty) return _noMatches(context);
    return [
      SliverList.list(
        children: [
          for (final playlist in found) _playlistRow(context, playlist),
        ],
      ),
    ];
  }

  Widget _playlistRow(
    BuildContext context,
    Playlist playlist, {
    Widget? handle,
  }) {
    final songs = resolveAll(context.app.library, playlist.songs);
    return _GroupRow(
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

  List<Widget> _playlists(BuildContext context, App app) {
    final collections = app.collections;
    final open = PageOpener.of(context);
    final l10n = context.l10n;
    final favorites = [
      for (final id in collections.favorites) ?app.library.byId(id),
    ];
    final (:played, :skipped) = app.stats.count(app.library.songs);
    final listed = math.min(played, GroupPage.statsLength);
    Widget icon(IconData icon) => CoverIcon(icon, size: Sizes.listImage);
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
            subtitle: l10n.songCount(listed),
            onTap: () => open(const GroupPage.stats(StatsList.recent)),
          ),
          _GroupRow(
            leading: icon(Icons.trending_up_rounded),
            title: l10n.mostPlayed,
            subtitle: l10n.songCount(listed),
            onTap: () => open(const GroupPage.stats(StatsList.most)),
          ),
          if (skipped > 0)
            _GroupRow(
              leading: icon(Icons.redo_rounded),
              title: l10n.oftenSkipped,
              subtitle: l10n.songCount(skipped),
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
          return Material(
            key: ValueKey(playlist.id),
            type: MaterialType.transparency,
            child: _playlistRow(
              context,
              playlist,
              handle: DragHandle(index: i),
            ),
          );
        },
      ),
    ];
  }
}

/// Albums in order, with what each was sorted by unless that was the date it was added.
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
        // The newest first, and those without a year last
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

final _mostSongs = Expando<List<SongGroup>>();

List<SongGroup> sortGroups(List<SongGroup> groups, GroupSort sort) =>
    switch (sort) {
      GroupSort.name => groups,
      GroupSort.songs => _mostSongs[groups] ??= _stable(
        groups,
        (a, b) => b.songs.length.compareTo(a.songs.length),
      ),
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
List<T> _stable<T>(List<T> items, int Function(T, T) compare) {
  final out = List.of(items);
  mergeSort(out, compare: compare);
  return out;
}

class _GroupSliver extends StatelessWidget {
  const _GroupSliver({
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
    final covers = context.app.covers;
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
        covers.readAround(context, groups, i, (g) => g.face);
        final group = groups[i];
        return _GroupRow(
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

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.locale,
    this.trailing = const [],
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Locale? locale;
  final VoidCallback onTap;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => ListRow(
    leading: leading,
    onTap: onTap,
    trailing: trailing,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          locale: locale,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodyLarge,
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium!.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    ),
  );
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
    if (platform is DesktopPlatform) {
      return EmptyState(
        icon: Icons.library_music_rounded,
        title: l10n.noMusicYet,
        text: l10n.noMusicInFolders(platform.folders.join(', ')),
        action: FilledButton(
          onPressed: () async {
            final added = await platform.addFolder(l10n.addFolder);
            if (added) app.library.rescanSoon();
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
