import 'package:material_ui/material_ui.dart';

import '../data/collections.dart';
import '../library/library.dart';
import '../library/m3u.dart';
import '../library/song.dart';
import '../platform/platform.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'l10n.dart';
import 'menu.dart';
import 'selection.dart';
import 'sheet_layout.dart';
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
    listenable: context.app.player,
    builder: (context, child) {
      final media = MediaQuery.of(context);
      final bottom = media.viewPadding.bottom;
      return MediaQuery(
        data: media.copyWith(
          viewPadding: media.viewPadding.copyWith(
            bottom: context.app.player.song == null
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

/// A page of songs with one subject.
class GroupPage extends StatefulWidget {
  const GroupPage._(this._kind, this._key);

  const GroupPage.artist(String name) : this._('Artist', name);
  const GroupPage.album((String, String) key) : this._('Album', key);
  const GroupPage.folder(String path) : this._('Folder', path);
  const GroupPage.genre(String name) : this._('Genre', name);
  const GroupPage.playlist(int id) : this._('Playlist', id);
  const GroupPage.favorites() : this._('Playlist', null);
  const GroupPage.stats(StatsList list) : this._('Stats', list);

  static const _statsLength = 100;

  static List<Song> recent(App app) =>
      app.stats.recent(app.library.songs).take(_statsLength).toList();

  static List<Song> most(App app) =>
      app.stats.most(app.library.songs).take(_statsLength).toList();

  final String _kind;
  final Object? _key;

  @override
  State<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> {
  String get _kind => widget._kind;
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

  _Content? _content(App app, AppLocalizations l10n) {
    final library = app.library;
    _Content? group(SongGroup? g, {bool round = false}) => g == null
        ? null
        : _Content(title: g.name, songs: g.songs, round: round);
    switch ((_kind, _key)) {
      case ('Artist', final String name):
        return group(library.artist(name), round: true);
      case ('Album', final (String, String) key):
        return group(library.album(key));
      case ('Folder', final String path):
        return group(library.folder(path));
      case ('Genre', final String name):
        return _Content(
          title: name,
          songs: library.genre(name),
          icon: Icons.sell_rounded,
        );
      case ('Playlist', final int id):
        final playlist = app.collections.playlist(id);
        if (playlist == null) return null;
        final found = resolveAll(library, playlist.songs);
        return _Content(
          title: playlist.name,
          songs: [for (final (_, song) in found) song],
          refs: [for (final (ref, _) in found) ref],
        );
      case ('Playlist', null):
        return _Content(
          title: l10n.favorites,
          songs: [
            for (final id in app.collections.favorites) ?library.byId(id),
          ],
          icon: Icons.favorite_rounded,
        );
      case ('Stats', StatsList.recent):
        return _Content(
          title: l10n.recentlyPlayed,
          songs: GroupPage.recent(app),
          icon: Icons.history_rounded,
        );
      case ('Stats', StatsList.most):
        return _Content(
          title: l10n.mostPlayed,
          songs: GroupPage.most(app),
          icon: Icons.trending_up_rounded,
        );
      case ('Stats', StatsList.skipped):
        return _Content(
          title: l10n.oftenSkipped,
          songs: app.stats.skippedOften(library.songs),
          icon: Icons.redo_rounded,
        );
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: ListenableBuilder(
        listenable: Listenable.merge([
          app.library,
          app.collections,
          if (_kind == 'Stats') app.stats,
        ]),
        builder: (context, _) {
          final content = _content(app, context.l10n);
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
          return _page(context, app, content);
        },
      ),
    );
  }

  Widget _page(BuildContext context, App app, _Content content) {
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
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(radius),
              ),
              child: Icon(
                content.icon,
                size: Space.xxxl,
                color: colors.onPrimaryContainer,
              ),
            )
          else
            CoverBox(
              face,
              covers: app.covers,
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
                    if (_kind == 'Album') all.first.albumKey.$2,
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
          FilledButton.icon(
            onPressed: songs.isEmpty
                ? null
                : () => app.player.playSongs(songs, shuffle: false),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(l10n.play),
          ),
          FilledButton.tonalIcon(
            onPressed: songs.isEmpty
                ? null
                : () => app.player.shuffleSongs(songs),
            icon: const Icon(Icons.shuffle_rounded),
            label: Text(l10n.shuffle),
          ),
          IconButton(
            tooltip: l10n.addToQueue,
            onPressed: songs.isEmpty
                ? null
                : () {
                    app.player.addToQueue(songs);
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
                backgroundColor: colors.surface,
                surfaceTintColor: Colors.transparent,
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
              SliverPadding(
                padding: EdgeInsets.only(bottom: bottomInset(context)),
              ),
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
    final app = context.app;
    return ListenableBuilder(
      listenable: app.player,
      builder: (context, _) => SliverReorderableList(
        itemCount: songs.length,
        itemExtent: SongRow.heightOf(context),
        onReorderItem: (from, to) {
          final rest = List.of(refs)..removeAt(from);
          app.collections.moveInPlaylist(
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
            current: app.player.song?.path == songs[i].path,
            playing: app.player.playing,
            onTap: () => app.player.playSongs(songs, start: i),
            extra: [
              MenuAction(
                Icons.remove_circle_outline_rounded,
                context.l10n.removeFromPlaylist,
                () => showUndo(
                  context,
                  context.l10n.removedFromPlaylist,
                  app.collections.removeFromPlaylist(id, {refs[i]}),
                ),
              ),
            ],
            trailing: ReorderableDragStartListener(
              index: i,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: SizedBox.square(
                  dimension: Sizes.target,
                  child: Icon(
                    Icons.drag_handle_rounded,
                    semanticLabel: context.l10n.reorder,
                  ),
                ),
              ),
            ),
          ),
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
    final collections = context.app.collections;
    final l10n = context.l10n;
    return MenuButton(
      tooltip: l10n.playlistOptions,
      icon: Icons.more_vert_rounded,
      items: [
        MenuEntry(l10n.rename, icon: Icons.edit_rounded, () async {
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
        MenuEntry(l10n.exportPlaylist, icon: Icons.save_alt_rounded, () async {
          final app = context.app;
          final playlist = collections.playlist(id)!;
          final songs = [
            for (final (_, song) in resolveAll(app.library, playlist.songs))
              song,
          ];
          final bool saved;
          try {
            saved = await app.platform.savePlaylist(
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
        MenuEntry(l10n.delete, icon: Icons.delete_outline_rounded, () {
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
            Icon(icon, size: Space.xxxl, color: theme.colorScheme.primary),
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
            if (action != null) ...[const SizedBox(height: Space.xl), action!],
          ],
        ),
      ),
    );
  }
}
