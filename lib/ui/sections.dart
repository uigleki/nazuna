import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../artwork/artwork.dart';
import '../data/settings.dart';
import '../library/library.dart';
import '../library/ordering.dart';
import '../library/search.dart';
import '../library/song_group.dart';
import '../library/sort.dart';
import '../model/song.dart';
import 'above_player.dart';
import 'accent.dart';
import 'empty_library.dart';
import 'empty_state.dart';
import 'group_page.dart';
import 'group_sliver.dart';
import 'jump_bar.dart';
import 'l10n.dart';
import 'page_opener.dart';
import 'playlists_section.dart';
import 'selection.dart';
import 'settings/folder_tree.dart';
import 'song_list.dart';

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
  late final _settings = context.read<Settings>();
  late final _library = context.read<Library>();
  late final _artwork = context.read<ArtworkController>();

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
    return ListenableBuilder(
      listenable: Listenable.merge([_library, _settings, widget.query]),
      builder: (context, _) {
        if (widget.section != Section.playlists) {
          if (!_library.ready && _library.songs.isEmpty) {
            return const Center(
              child: Accent(child: CircularProgressIndicator()),
            );
          }
          if (_library.songs.isEmpty) return const EmptyLibrary();
        }
        final songs = widget.section == Section.songs
            ? _songs()
            : const <Song>[];
        final list = JumpBar(
          colors: () => _artwork.colors,
          controller: _scroll,
          bottom: bottomInset(context),
          letter: _letter(),
          child: CustomScrollView(
            key: _searching ? null : PageStorageKey(widget.section),
            controller: _scroll,
            slivers: [
              if (widget.section == Section.playlists && !_searching) ...[
                const PlaylistShortcuts(),
                const PlaylistsSliver(),
              ] else
                _SectionSliver(
                  section: widget.section,
                  query: widget.query.value.trim(),
                  songs: songs,
                ),
              const SongsEnd(),
            ],
          ),
        );
        if (widget.section != Section.songs) return list;
        return SelectableSongs(songs: songs, child: list);
      },
    );
  }

  String Function(double fraction)? _letter() {
    if (_searching) return null;
    final keys = switch (widget.section) {
      Section.songs => sortSongs(_library.songs, _settings.sort).keys,
      Section.albums => sortAlbums(_library.albums, _settings.albumSort).keys,
      Section.artists => _keys(_library.artists),
      Section.folders => _keys(_library.folders),
      Section.genres => _keys(_library.genres),
      Section.playlists => null,
    };
    if (keys == null || keys.isEmpty) return null;
    final years =
        widget.section == Section.albums &&
        _settings.albumSort == AlbumSort.year;
    return (fraction) {
      final key =
          keys[(fraction * keys.length).floor().clamp(0, keys.length - 1)];
      return years ? key : letterOf(key);
    };
  }

  GroupSort get _groupSort => _settings.groupSort(widget.section);

  List<String>? _keys(List<SongGroup> groups) => switch (_groupSort) {
    GroupSort.name => [for (final g in groups) g.sortKey],
    GroupSort.songs => null,
  };

  bool get _searching => widget.query.value.trim().isNotEmpty;

  List<Song> _songs() {
    final query = widget.query.value;
    return query.trim().isEmpty
        ? sortSongs(_library.songs, _settings.sort).songs
        : searchSongs(_library.songs, query);
  }
}

/// What a section lists, narrowed to what matches [query] unless that is empty.
class _SectionSliver extends StatelessWidget {
  const _SectionSliver({
    required this.section,
    required this.query,
    required this.songs,
  });

  final Section section;
  final String query;

  /// What the section of songs lists.
  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    final library = context.watch<Library>();
    final l10n = context.l10n;
    final grid = settings.isGrid(section);
    final sort = settings.groupSort(section);
    switch (section) {
      case Section.songs:
        if (songs.isEmpty) return NoMatches(query);
        return SongSliver(songs: songs, isLibrary: query.isEmpty, grid: grid);
      case Section.artists:
        return _FoundGroups(
          groups: sortGroups(library.artists, sort),
          query: query,
          grid: grid,
          round: true,
          page: (g) => GroupPage.artist(g.name),
        );
      case Section.albums:
        String artist(SongGroup g) => g.songs.first.albumKey.$2;
        return _FoundGroups(
          groups: sortAlbums(library.albums, settings.albumSort).albums,
          query: query,
          grid: grid,
          subtitle: artist,
          also: artist,
          page: (g) => GroupPage.album(g.songs.first.albumKey),
        );
      case Section.folders:
        String parent(SongGroup g) => p.dirname(g.songs.first.folder);
        return _FoundGroups(
          groups: sortGroups(library.folders, sort),
          query: query,
          grid: grid,
          subtitle: (g) =>
              '${l10n.songCount(g.songs.length)} · '
              '${shortPath(parent(g), l10n)}',
          also: parent,
          page: (g) => GroupPage.folder(g.songs.first.folder),
        );
      case Section.genres:
        if (library.genres.isEmpty && query.isEmpty) {
          return EmptySliver(
            icon: Icons.sell_rounded,
            title: l10n.nothingHereYet,
            text: l10n.genresEmpty,
          );
        }
        return _FoundGroups(
          groups: sortGroups(library.genres, sort),
          query: query,
          grid: grid,
          page: (g) => GroupPage.genre(g.name),
        );
      case Section.playlists:
        return FoundPlaylists(query);
    }
  }
}

/// The [groups] that match [query], each of which opens its [page].
class _FoundGroups extends StatelessWidget {
  const _FoundGroups({
    required this.groups,
    required this.query,
    required this.grid,
    required this.page,
    this.subtitle,
    this.also,
    this.round = false,
  });

  final List<SongGroup> groups;
  final String query;
  final bool grid;
  final Widget Function(SongGroup) page;

  /// How many songs there are, unless given.
  final String Function(SongGroup)? subtitle;

  /// What a search looks through besides the name.
  final String Function(SongGroup)? also;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final found = searchGroups(groups, query, also: also);
    if (found.isEmpty) return NoMatches(query);
    final open = PageOpener.of(context);
    final l10n = context.l10n;
    return GroupSliver(
      groups: found,
      subtitle: subtitle ?? (g) => l10n.songCount(g.songs.length),
      round: round,
      grid: grid,
      onTap: (g) => open(page(g)),
    );
  }
}
