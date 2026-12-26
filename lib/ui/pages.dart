import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/collections.dart';
import '../data/stats.dart';
import '../library/library.dart';
import '../library/m3u.dart';
import '../library/song.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import 'accent.dart';
import 'cover_box.dart';
import 'drag_handle.dart';
import 'l10n.dart';
import 'menu.dart';
import 'player/sheet_layout.dart';
import 'selection.dart';
import 'song_actions.dart';
import 'song_list.dart';
import 'theme.dart';
import 'tokens.dart';

/// The space to leave free at the bottom of a page, which [AbovePlayer] gives.
double bottomInset(BuildContext context) =>
    MediaQuery.viewPaddingOf(context).bottom;

/// Counts the mini player, while there is one, among what covers the bottom of [child].
class AbovePlayer extends StatelessWidget {
  const AbovePlayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.read<PlayerController>(),
    builder: (context, child) {
      final media = MediaQuery.of(context);
      final bottom = media.viewPadding.bottom;
      return MediaQuery(
        data: media.copyWith(
          viewPadding: media.viewPadding.copyWith(
            bottom: context.read<PlayerController>().song == null
                ? bottom + Space.s
                : SheetLayout.inset(media.size, bottom),
          ),
        ),
        child: child!,
      );
    },
    child: child,
  );
}

/// What an artist, album, folder, genre, or playlist page shows.
class _Content {
  const _Content({
    required this.title,
    required this.songs,
    this.refs,
    this.round = false,
    this.icon,
  });

  final String title;
  final List<Song> songs;

  /// The stored entries behind [songs], on pages that can be edited.
  final List<PlaylistEntry>? refs;
  final bool round;
  final IconData? icon;
}

enum StatsList { recent, most, skipped }

enum _Kind { artist, album, folder, genre, playlist, favorites, stats }

/// A page of songs with one subject.
class GroupPage extends StatefulWidget {
  const GroupPage._(this._kind, this._key);

  const GroupPage.artist(String name) : this._(_Kind.artist, name);
  const GroupPage.album((String, String) key) : this._(_Kind.album, key);
  const GroupPage.folder(String path) : this._(_Kind.folder, path);
  const GroupPage.genre(String name) : this._(_Kind.genre, name);
  const GroupPage.playlist(int id) : this._(_Kind.playlist, id);
  const GroupPage.favorites() : this._(_Kind.favorites, null);
  const GroupPage.stats(StatsList list) : this._(_Kind.stats, list);

  /// How many songs the recent and the most played ones go down to.
  static const statsLength = 100;

  final _Kind _kind;
  final Object? _key;

  @override
  State<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> {
  late final _collections = context.read<Collections>();
  late final _library = context.read<Library>();
  late final _player = context.read<PlayerController>();
  late final _stats = context.read<PlayStats>();

  _Kind get _kind => widget._kind;
  Object? get _key => widget._key;

  /// What the songs are narrowed to, while searching.
  String? _query;
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _closeSearch() => setState(() {
    _query = null;
    _text.clear();
  });

  _Content? _content(AppLocalizations l10n) {
    _Content? group(SongGroup? g, {bool round = false}) => g == null
        ? null
        : _Content(title: g.name, songs: g.songs, round: round);
    switch (_kind) {
      case _Kind.artist:
        return group(_library.artist(_key! as String), round: true);
      case _Kind.album:
        return group(_library.album(_key! as (String, String)));
      case _Kind.folder:
        return group(_library.folder(_key! as String));
      case _Kind.genre:
        final name = _key! as String;
        return _Content(title: name, songs: _library.genre(name));
      case _Kind.playlist:
        final playlist = _collections.playlist(_key! as int);
        if (playlist == null) return null;
        final found = resolveAll(_library, playlist.songs);
        return _Content(
          title: playlist.name,
          songs: [for (final (_, song) in found) song],
          refs: [for (final (ref, _) in found) ref],
        );
      case _Kind.favorites:
        return _Content(
          title: l10n.favorites,
          songs: [for (final id in _collections.favorites) ?_library.byId(id)],
          icon: Icons.favorite_rounded,
        );
      case _Kind.stats:
        final songs = _library.songs;
        return switch (_key! as StatsList) {
          StatsList.recent => _Content(
            title: l10n.recentlyPlayed,
            songs: _stats.recent(songs).take(GroupPage.statsLength).toList(),
            icon: Icons.history_rounded,
          ),
          StatsList.most => _Content(
            title: l10n.mostPlayed,
            songs: _stats.most(songs).take(GroupPage.statsLength).toList(),
            icon: Icons.trending_up_rounded,
          ),
          StatsList.skipped => _Content(
            title: l10n.oftenSkipped,
            songs: _stats.skippedOften(songs),
            icon: Icons.redo_rounded,
          ),
        };
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _library,
          _collections,
          if (_kind == _Kind.stats) _stats,
        ]),
        builder: (context, _) {
          final content = _content(context.l10n);
          if (content == null) {
            return Stack(
              children: [
                EmptyState(
                  icon: Icons.search_off_rounded,
                  title: context.l10n.noLongerHere,
                  text: context.l10n.noLongerHereText,
                ),
                SafeArea(
                  child: BackButton(onPressed: Navigator.of(context).pop),
                ),
              ],
            );
          }
          return _page(context, content);
        },
      ),
    );
  }

  Widget _page(BuildContext context, _Content content) {
    final id = _key;
    final all = content.songs;
    final query = _query ?? '';
    final found = query.trim().isEmpty
        ? null
        : filter(all, query, (s) => s.search);
    final songs = found == null ? all : [for (final i in found) all[i]];
    final refs = found == null || content.refs == null
        ? content.refs
        : [for (final i in found) content.refs![i]];
    final total = all.fold(Duration.zero, (sum, s) => sum + s.duration);
    final l10n = context.l10n;
    final window = WindowClass.of(MediaQuery.sizeOf(context).width);
    final compact = window == WindowClass.compact;
    final margin = window.margin;
    final size = compact ? 128.0 : 192.0;
    final radius = compact ? Corner.large : Corner.extraLarge;
    final colors = Theme.of(context).colorScheme;
    final face = all.where((s) => s.hasCover).firstOrNull ?? all.firstOrNull;
    final locale = face == null ? null : songLocale(face);

    final header = Padding(
      padding: EdgeInsets.fromLTRB(margin, Space.s, margin, Space.l),
      child: Row(
        spacing: margin,
        children: [
          if (content.icon != null)
            CoverIcon(content.icon!, size: size, radius: radius)
          else
            CoverBox(
              face,
              size: size,
              radius: content.round ? size / 2 : radius,
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  content.title,
                  locale: locale,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: compact
                      ? context.text.headlineSmall
                      : context.text.headlineLarge,
                ),
                const SizedBox(height: Space.xs),
                Text(
                  [
                    if (_kind == _Kind.album) all.first.albumKey.$2,
                    l10n.songCount(all.length),
                    if (all.isNotEmpty) formatDuration(total),
                  ].join(' · '),
                  locale: locale,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium!.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final play = Padding(
      padding: EdgeInsets.fromLTRB(margin, 0, margin, Space.s),
      child: Wrap(
        spacing: Space.s,
        runSpacing: Space.s,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Accent(
            child: FilledButton.icon(
              onPressed: songs.isEmpty
                  ? null
                  : () => _player.playSongs(songs, shuffle: false),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(l10n.play),
            ),
          ),
          Accent(
            child: FilledButton.tonalIcon(
              onPressed: songs.isEmpty
                  ? null
                  : () => _player.shuffleSongs(songs),
              icon: const Icon(Icons.shuffle_rounded),
              label: Text(l10n.shuffle),
            ),
          ),
          IconButton(
            tooltip: l10n.addToQueue,
            onPressed: songs.isEmpty
                ? null
                : () {
                    _player.addToQueue(songs);
                    showMessage(context, l10n.addedSongsToQueue(songs.length));
                  },
            icon: const Icon(Icons.queue_music_rounded),
          ),
          IconButton(
            tooltip: l10n.addToPlaylist,
            onPressed: songs.isEmpty
                ? null
                : () => showAddToPlaylist(context, songs),
            icon: const Icon(Icons.playlist_add_rounded),
          ),
        ],
      ),
    );

    final searching = _query != null;
    return PopScope(
      canPop: !searching,
      onPopInvokedWithResult: (popped, _) {
        // A blocked pop calls every pop scope of the route, the selection's too.
        if (!popped && !SongSelection.picking.value) _closeSearch();
      },
      child: SelectableSongs(
        songs: songs,
        playlist: id is int ? id : null,
        refs: refs,
        child: Scrollbar(
          child: CustomScrollView(
            primary: true,
            slivers: [
              SliverAppBar(
                pinned: true,
                title: searching
                    ? TextField(
                        controller: _text,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        onChanged: (text) => setState(() => _query = text),
                        decoration: InputDecoration(
                          hintText: l10n.searchIn(content.title),
                          border: InputBorder.none,
                        ),
                      )
                    : null,
                actions: [
                  if (searching)
                    IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .closeButtonTooltip,
                      onPressed: _closeSearch,
                      icon: const Icon(Icons.close_rounded),
                    )
                  else if (all.isNotEmpty)
                    IconButton(
                      tooltip: l10n.search,
                      onPressed: () => setState(() => _query = ''),
                      icon: const Icon(Icons.search_rounded),
                    ),
                  if (id is int && !searching)
                    PlaylistMenu(
                      id: id,
                      onDeleted: () {
                        Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
              SliverToBoxAdapter(child: header),
              SliverToBoxAdapter(child: play),
              if (found != null && songs.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.search_off_rounded,
                    title: l10n.noMatches,
                    text: l10n.noMatchesText(query),
                  ),
                )
              else if (songs.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: content.icon ?? Icons.queue_music_rounded,
                    title: l10n.nothingHereYet,
                    text: switch (_key) {
                      null => l10n.favoritesEmpty,
                      StatsList.skipped => l10n.oftenSkippedEmpty,
                      StatsList() => l10n.recentlyPlayedEmpty,
                      _ => l10n.playlistEmpty,
                    },
                  ),
                )
              else if (id is int && refs != null && found == null)
                _PlaylistSliver(id: id, songs: songs, refs: refs)
              else
                SongSliver(songs: songs),
              const SongsEnd(),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistSliver extends StatelessWidget {
  const _PlaylistSliver({
    required this.id,
    required this.songs,
    required this.refs,
  });

  final int id;
  final List<Song> songs;
  final List<PlaylistEntry> refs;

  @override
  Widget build(BuildContext context) {
    final collections = context.read<Collections>();
    final player = context.read<PlayerController>();
    return SliverReorderableList(
      itemCount: songs.length,
      itemExtent: SongRow.heightOf(context),
      onReorderItem: (from, to) {
        final rest = List.of(refs)..removeAt(from);
        collections.moveInPlaylist(
          id,
          refs[from],
          to < rest.length ? rest[to] : null,
        );
      },
      itemBuilder: (context, i) => Material(
        key: ObjectKey(refs[i]),
        type: MaterialType.transparency,
        child: SongRow(
          song: songs[i],
          index: i,
          onTap: () => player.playSongs(songs, start: i),
          extra: [
            MenuAction(
              Icons.remove_circle_outline_rounded,
              context.l10n.removeFromPlaylist,
              () => showUndo(
                context,
                context.l10n.removedFromPlaylist,
                collections.removeFromPlaylist(id, {refs[i]}),
              ),
            ),
          ],
          trailing: DragHandle(index: i),
        ),
      ),
    );
  }
}

class PlaylistMenu extends StatelessWidget {
  const PlaylistMenu({super.key, required this.id, this.onDeleted});

  final int id;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final collections = context.read<Collections>();
    final l10n = context.l10n;
    return MenuButton(
      tooltip: l10n.playlistOptions,
      icon: Icons.more_vert_rounded,
      items: [
        MenuAction(Icons.edit_rounded, l10n.rename, () async {
          final name = collections.playlist(id)!.name;
          final next = await askName(
            context,
            title: l10n.renamePlaylist,
            initial: name,
          );
          if (next == null || next == name) return;
          final undo = collections.renamePlaylist(id, next);
          if (context.mounted) {
            showUndo(context, l10n.renamedTo(next), undo);
          }
        }),
        MenuAction(Icons.save_alt_rounded, l10n.exportPlaylist, () async {
          final library = context.read<Library>();
          final platform = context.read<AppPlatform>();
          final playlist = collections.playlist(id)!;
          final songs = [
            for (final (_, song) in resolveAll(library, playlist.songs)) song,
          ];
          final bool saved;
          try {
            saved = await platform.savePlaylist(
              context.l10n.exportPlaylistTitle,
              playlist.name,
              writeM3u(songs),
            );
          } on Exception catch (error) {
            if (context.mounted) {
              showMessage(context, l10n.exportFailed(reasonOf(error)));
            }
            return;
          }
          if (saved && context.mounted) {
            showMessage(context, l10n.exportedPlaylist(playlist.name));
          }
        }),
        MenuAction(Icons.delete_outline_rounded, l10n.delete, () {
          final name = collections.playlist(id)!.name;
          final undo = collections.deletePlaylist(id);
          showUndo(context, l10n.deletedPlaylist(name), undo);
          onDeleted?.call();
        }),
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Accent.builder(
              builder: (context) => Icon(
                icon,
                size: Space.xxxl,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: Space.l),
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: Space.s),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: Space.xl),
              Accent(child: action!),
            ],
          ],
        ),
      ),
    );
  }
}
