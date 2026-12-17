import 'package:material_ui/material_ui.dart';

import '../data/collections.dart';
import '../library/library.dart';
import '../library/m3u.dart';
import '../library/song.dart';
import '../platform/platform.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'l10n.dart';
import 'selection.dart';
import 'sheet_layout.dart';
import 'song_actions.dart';
import 'song_list.dart';
import 'theme.dart';

double bottomInset(BuildContext context) {
  final playing = context.app.player.song != null;
  final bottom = MediaQuery.viewPaddingOf(context).bottom;
  return playing
      ? SheetLayout.inset(MediaQuery.sizeOf(context), bottom)
      : bottom + 8;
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
  final List<SongRef>? refs;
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
        final found = resolveAll(library, app.collections.favorites);
        return _Content(
          title: l10n.favorites,
          songs: [for (final (_, song) in found) song],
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
    final desktop = isDesktop(context);
    final size = desktop ? 176.0 : 120.0;
    final colors = Theme.of(context).colorScheme;
    final face = all.where((s) => s.hasCover).firstOrNull ?? all.firstOrNull;
    final locale = face == null ? null : songLocale(face);

    final header = Padding(
      padding: EdgeInsets.fromLTRB(desktop ? 24 : 20, 8, 20, 18),
      child: Row(
        spacing: 20,
        children: [
          if (content.icon != null)
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(
                content.icon,
                size: size * 0.4,
                color: colors.onPrimaryContainer,
              ),
            )
          else
            CoverBox(
              face,
              covers: app.covers,
              size: size,
              radius: content.round ? size / 2 : 22,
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
                  style: TextStyle(
                    fontSize: desktop ? 34 : 24,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    if (_kind == 'Album') all.first.albumKey.$2,
                    l10n.songCount(all.length),
                    if (all.isNotEmpty) formatDuration(total),
                  ].join(' · '),
                  locale: locale,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final play = Padding(
      padding: EdgeInsets.fromLTRB(desktop ? 24 : 20, 0, 20, 12),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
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
        if (!popped) _closeSearch();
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
  final List<SongRef> refs;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return ListenableBuilder(
      listenable: app.player,
      builder: (context, _) => SliverReorderableList(
        itemCount: songs.length,
        itemExtent: SongRow.height,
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
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 14, 12),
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
    return PopupMenuButton<VoidCallback>(
      tooltip: l10n.playlistOptions,
      useRootNavigator: true,
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (run) => run(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () async {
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
          },
          child: Text(l10n.rename),
        ),
        PopupMenuItem(
          value: () async {
            final app = context.app;
            final playlist = collections.playlist(id)!;
            final songs = [
              for (final (_, song) in resolveAll(app.library, playlist.songs))
                song,
            ];
            final bool saved;
            try {
              saved = await app.platform.savePlaylist(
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
          },
          child: Text(l10n.exportPlaylist),
        ),
        PopupMenuItem(
          value: () {
            final name = collections.playlist(id)!.name;
            final messenger = context;
            final undo = collections.deletePlaylist(id);
            showUndo(messenger, l10n.deletedPlaylist(name), undo);
            onDeleted?.call();
          },
          child: Text(l10n.delete),
        ),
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
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}
