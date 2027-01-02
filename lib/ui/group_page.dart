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
import 'list_row.dart';
import 'menu.dart';
import 'messages.dart';
import 'panels.dart';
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
    this.subtitle,
    this.playlist,
    this.round = false,
    this.icon,
    this.emptyText,
  });

  final String title;
  final List<Song> songs;

  /// Shown before how many songs there are.
  final String? subtitle;

  /// The playlist the page is of, which can be edited, with the stored entries behind [songs].
  final ({int id, List<PlaylistEntry> refs})? playlist;
  final bool round;
  final IconData? icon;

  /// Shown while there are no songs, instead of how to add some to a playlist.
  final String? emptyText;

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
    _Content? group(SongGroup? g, {String? subtitle, bool round = false}) =>
        g == null
        ? null
        : _Content(
            title: g.name,
            songs: g.songs,
            subtitle: subtitle,
            round: round,
          );
    switch (_kind) {
      case _Kind.artist:
        return group(_library.artist(_key! as String), round: true);
      case _Kind.album:
        final (_, artist) = _key! as (String, String);
        return group(
          _library.album(_key! as (String, String)),
          subtitle: artist,
        );
      case _Kind.folder:
        return group(_library.folder(_key! as String));
      case _Kind.genre:
        final name = _key! as String;
        return _Content(
          title: name,
          songs: _library.genre(name),
          emptyText: l10n.genresEmpty,
        );
      case _Kind.playlist:
        final playlist = _collections.playlist(_key! as int);
        if (playlist == null) return null;
        final found = _library.resolve(playlist.songs);
        return _Content(
          title: playlist.name,
          songs: [for (final (_, song) in found) song],
          playlist: (
            id: playlist.id,
            refs: [for (final (ref, _) in found) ref],
          ),
        );
      case _Kind.favorites:
        return _Content(
          title: l10n.favorites,
          songs: [for (final id in _collections.favorites) ?_library.byId(id)],
          icon: Icons.favorite_rounded,
          emptyText: l10n.favoritesEmpty,
        );
      case _Kind.stats:
        final songs = _library.songs;
        return switch (_key! as StatsList) {
          StatsList.recent => _Content(
            title: l10n.recentlyPlayed,
            songs: _stats.recent(songs),
            icon: Icons.history_rounded,
            emptyText: l10n.recentlyPlayedEmpty,
          ),
          StatsList.most => _Content(
            title: l10n.mostPlayed,
            songs: _stats.most(songs),
            icon: Icons.trending_up_rounded,
            emptyText: l10n.recentlyPlayedEmpty,
          ),
          StatsList.skipped => _Content(
            title: l10n.oftenSkipped,
            songs: _stats.skippedOften(songs),
            icon: Icons.redo_rounded,
            emptyText: l10n.oftenSkippedEmpty,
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
          return _SongsPage(content);
        },
      ),
    );
  }
}

/// The songs of a [GroupPage], which can be searched and picked.
class _SongsPage extends StatefulWidget {
  const _SongsPage(this.content);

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
    final content = widget.content;
    final playlist = content.playlist;
    final all = content.songs;
    final query = _query ?? '';
    final found = query.trim().isEmpty
        ? null
        : filter(all, query, (s) => s.search);
    final songs = found == null ? all : [for (final i in found) all[i]];
    final l10n = context.l10n;
    final searching = _query != null;
    return PopScope(
      canPop: !searching,
      onPopInvokedWithResult: (popped, _) {
        // A blocked pop calls every pop scope of the route, the selection's too.
        if (!popped && !context.read<Picking>().on.value) _closeSearch();
      },
      child: SelectableSongs(
        songs: songs,
        remove: playlist == null
            ? null
            : (places) =>
                  context.read<Collections>().removeFromPlaylist(playlist.id, {
                    for (final i in places)
                      playlist.refs[found == null ? i : found[i]],
                  }),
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
                  if (playlist != null && !searching)
                    PlaylistMenu(
                      id: playlist.id,
                      onDeleted: () {
                        Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
              SliverToBoxAdapter(child: _GroupHeader(content)),
              SliverToBoxAdapter(child: _GroupActions(songs: songs)),
              if (found != null && songs.isEmpty)
                NoMatches(query)
              else if (songs.isEmpty)
                EmptySliver(
                  icon: content.icon ?? Icons.queue_music_rounded,
                  title: l10n.nothingHereYet,
                  text: content.emptyText ?? l10n.playlistEmpty,
                )
              else if (playlist != null && found == null)
                _PlaylistSliver(
                  id: playlist.id,
                  songs: songs,
                  refs: playlist.refs,
                )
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
  const _GroupHeader(this.content);

  final _Content content;

  @override
  Widget build(BuildContext context) {
    final all = content.songs;
    final total = all.fold(Duration.zero, (sum, s) => sum + s.duration);
    final window = WindowClass.at(context);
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
                    if (content.subtitle case final subtitle?
                        when subtitle.isNotEmpty)
                      subtitle,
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
    final margin = WindowClass.at(context).margin;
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
    // The list may be gone by the time its songs' menu is chosen from
    final outside = outsidePlayer(context);
    return SliverReorderableList(
      itemCount: songs.length,
      itemExtent: ListRow.heightOf(context),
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
                outside,
                outside.l10n.removedFromPlaylist,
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
