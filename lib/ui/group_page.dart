import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/collections.dart';
import '../data/stats.dart';
import '../library/library.dart';
import '../library/search.dart';
import '../library/song_group.dart';
import '../model/song.dart';
import '../playback/player.dart';
import 'accent.dart';
import 'cover_box.dart';
import 'drag_handle.dart';
import 'empty_state.dart';
import 'l10n.dart';
import 'menu.dart';
import 'messages.dart';
import 'playlist_menu.dart';
import 'selection.dart';
import 'song_list.dart';
import 'song_menu.dart';
import 'song_row.dart';
import 'theme.dart';
import 'tokens.dart';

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

  /// The face of the page, where it has no icon.
  Song? get face =>
      songs.where((s) => s.hasCover).firstOrNull ?? songs.firstOrNull;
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
  late final _stats = context.read<PlayStats>();

  _Kind get _kind => widget._kind;
  Object? get _key => widget._key;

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
        final found = _library.resolve(playlist.songs);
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
          return _SongsPage(kind: _kind, id: _key, content: content);
        },
      ),
    );
  }
}

/// The songs of a [GroupPage], which can be searched and picked.
class _SongsPage extends StatefulWidget {
  const _SongsPage({
    required this.kind,
    required this.id,
    required this.content,
  });

  final _Kind kind;
  final Object? id;
  final _Content content;

  @override
  State<_SongsPage> createState() => _SongsPageState();
}

class _SongsPageState extends State<_SongsPage> {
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

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final content = widget.content;
    final all = content.songs;
    final query = _query ?? '';
    final found = query.trim().isEmpty
        ? null
        : filter(all, query, (s) => s.search);
    final songs = found == null ? all : [for (final i in found) all[i]];
    final refs = found == null || content.refs == null
        ? content.refs
        : [for (final i in found) content.refs![i]];
    final l10n = context.l10n;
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
              SliverToBoxAdapter(
                child: _GroupHeader(kind: widget.kind, content: content),
              ),
              SliverToBoxAdapter(child: _GroupActions(songs: songs)),
              if (found != null && songs.isEmpty)
                NoMatches(query)
              else if (songs.isEmpty)
                EmptySliver(
                  icon: content.icon ?? Icons.queue_music_rounded,
                  title: l10n.nothingHereYet,
                  text: switch (id) {
                    null => l10n.favoritesEmpty,
                    StatsList.skipped => l10n.oftenSkippedEmpty,
                    StatsList() => l10n.recentlyPlayedEmpty,
                    _ => l10n.playlistEmpty,
                  },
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

/// What the page is about, over how much there is of it.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.kind, required this.content});

  final _Kind kind;
  final _Content content;

  @override
  Widget build(BuildContext context) {
    final all = content.songs;
    final total = all.fold(Duration.zero, (sum, s) => sum + s.duration);
    final window = WindowClass.of(MediaQuery.sizeOf(context).width);
    final compact = window == WindowClass.compact;
    final margin = window.margin;
    final size = compact ? 128.0 : 192.0;
    final radius = compact ? Corner.large : Corner.extraLarge;
    final face = content.face;
    final locale = face == null ? null : songLocale(face);
    return Padding(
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
                    if (kind == _Kind.album) all.first.albumKey.$2,
                    context.l10n.songCount(all.length),
                    if (all.isNotEmpty) formatDuration(total),
                  ].join(' · '),
                  locale: locale,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium!.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Plays all of [songs], or puts them somewhere.
class _GroupActions extends StatelessWidget {
  const _GroupActions({required this.songs});

  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final l10n = context.l10n;
    final margin = WindowClass.of(MediaQuery.sizeOf(context).width).margin;
    return Padding(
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
                  : () => player.playSongs(songs, shuffle: false),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(l10n.play),
            ),
          ),
          Accent(
            child: FilledButton.tonalIcon(
              onPressed: songs.isEmpty
                  ? null
                  : () => player.shuffleSongs(songs),
              icon: const Icon(Icons.shuffle_rounded),
              label: Text(l10n.shuffle),
            ),
          ),
          IconButton(
            tooltip: l10n.addToQueue,
            onPressed: songs.isEmpty
                ? null
                : () {
                    player.addToQueue(songs);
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
