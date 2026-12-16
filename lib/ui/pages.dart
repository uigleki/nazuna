import 'package:material_ui/material_ui.dart';

import '../data/collections.dart';
import '../library/library.dart';
import '../library/song.dart';
import 'app_scope.dart';
import 'covers.dart';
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

/// A page of songs with one subject.
class GroupPage extends StatelessWidget {
  const GroupPage._(this._kind, this._key);

  const GroupPage.artist(String name) : this._('Artist', name);
  const GroupPage.album((String, String) key) : this._('Album', key);
  const GroupPage.folder(String path) : this._('Folder', path);
  const GroupPage.genre(String name) : this._('Genre', name);
  const GroupPage.playlist(int id) : this._('Playlist', id);
  const GroupPage.favorites() : this._('Playlist', null);

  final String _kind;
  final Object? _key;

  _Content? _content(App app) {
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
          title: 'Favorites',
          songs: [for (final (_, song) in found) song],
          icon: Icons.favorite_rounded,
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
        listenable: Listenable.merge([app.library, app.collections]),
        builder: (context, _) {
          final content = _content(app);
          if (content == null) {
            return Stack(
              children: [
                const EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No longer here',
                  text: 'Its files were moved, changed, or removed.',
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
    final songs = content.songs;
    final refs = content.refs;
    final total = songs.fold(Duration.zero, (sum, s) => sum + s.duration);
    final count = songs.length == 1 ? '1 song' : '${songs.length} songs';
    final desktop = isDesktop(context);
    final size = desktop ? 176.0 : 120.0;
    final colors = Theme.of(context).colorScheme;
    final face =
        songs.where((s) => s.hasCover).firstOrNull ?? songs.firstOrNull;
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
                    if (_kind == 'Album') songs.first.albumKey.$2,
                    count,
                    if (songs.isNotEmpty) formatDuration(total),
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
      child: Row(
        spacing: 10,
        children: [
          FilledButton.icon(
            onPressed: songs.isEmpty
                ? null
                : () => app.player.playSongs(songs, shuffle: false),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Play'),
          ),
          FilledButton.tonalIcon(
            onPressed: songs.isEmpty
                ? null
                : () => app.player.shuffleSongs(songs),
            icon: const Icon(Icons.shuffle_rounded),
            label: const Text('Shuffle'),
          ),
          IconButton(
            tooltip: 'Add to queue',
            onPressed: songs.isEmpty
                ? null
                : () {
                    app.player.addToQueue(songs);
                    showMessage(context, 'Added $count to the queue');
                  },
            icon: const Icon(Icons.queue_music_rounded),
          ),
          IconButton(
            tooltip: 'Add to playlist',
            onPressed: songs.isEmpty
                ? null
                : () => showAddToPlaylist(context, songs),
            icon: const Icon(Icons.playlist_add_rounded),
          ),
        ],
      ),
    );

    return Scrollbar(
      child: CustomScrollView(
        primary: true,
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            actions: [
              if (id is int)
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
          if (songs.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: content.icon ?? Icons.queue_music_rounded,
                title: 'Nothing here yet',
                text: _key == null
                    ? 'Tap the heart on a song to keep it here.'
                    : 'Add songs from their menu.',
              ),
            )
          else if (id is int && refs != null)
            _PlaylistSliver(id: id, songs: songs, refs: refs)
          else
            SongSliver(songs: songs),
          SliverPadding(padding: EdgeInsets.only(bottom: bottomInset(context))),
        ],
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
            current: app.player.song?.path == songs[i].path,
            playing: app.player.playing,
            onTap: () => app.player.playSongs(songs, start: i),
            extra: [
              MenuAction(
                Icons.remove_circle_outline_rounded,
                'Remove from playlist',
                () => showUndo(
                  context,
                  'Removed from playlist',
                  app.collections.removeFromPlaylist(id, refs[i]),
                ),
              ),
            ],
            trailing: ReorderableDragStartListener(
              index: i,
              child: const MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(4, 12, 14, 12),
                  child: Icon(
                    Icons.drag_handle_rounded,
                    semanticLabel: 'Reorder',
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
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Playlist options',
      useRootNavigator: true,
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (run) => run(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () async {
            final name = collections.playlist(id)!.name;
            final next = await askName(
              context,
              title: 'Rename playlist',
              initial: name,
            );
            if (next == null || next == name) return;
            final undo = collections.renamePlaylist(id, next);
            if (context.mounted) showUndo(context, 'Renamed to $next', undo);
          },
          child: const Text('Rename'),
        ),
        PopupMenuItem(
          value: () {
            final name = collections.playlist(id)!.name;
            final messenger = context;
            final undo = collections.deletePlaylist(id);
            showUndo(messenger, 'Deleted "$name"', undo);
            onDeleted?.call();
          },
          child: const Text('Delete'),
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
