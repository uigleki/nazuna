import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/collections.dart';
import '../data/stats.dart';
import '../library/library.dart';
import '../model/song.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import 'cover_box.dart';
import 'group_page.dart';
import 'l10n.dart';
import 'menu.dart';
import 'messages.dart';
import 'page_opener.dart';
import 'panels.dart';
import 'player/sheet_layout.dart';
import 'song_text.dart';
import 'theme.dart';
import 'tokens.dart';

List<MenuAction> songActions(
  BuildContext context,
  Song song, {
  List<MenuAction> extra = const [],
}) {
  final collections = context.read<Collections>();
  final library = context.read<Library>();
  final player = context.read<PlayerController>();
  final platform = context.read<AppPlatform>();
  final open = PageOpener.of(context);
  final favorite = collections.isFavorite(song);
  final l10n = context.l10n;
  return [
    MenuAction(Icons.playlist_play_rounded, l10n.playNext, () {
      player.playNext([song]);
      showMessage(context, l10n.playsNext);
    }),
    MenuAction(Icons.queue_music_rounded, l10n.addToQueue, () {
      player.addToQueue([song]);
      showMessage(context, l10n.addedToQueue);
    }),
    MenuAction(
      Icons.playlist_add_rounded,
      l10n.addToPlaylistMenu,
      () => showAddToPlaylist(context, [song]),
    ),
    MenuAction(
      favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      favorite ? l10n.removeFromFavorites : l10n.addToFavorites,
      () {
        final undo = collections.toggleFavorite(song);
        if (favorite) showUndo(context, l10n.removedFromFavorites, undo);
      },
    ),
    ...extra,
    // One played from outside the library has no pages there
    for (final artist in song.artists)
      if (library.artist(artist) != null)
        MenuAction(
          Icons.person_rounded,
          artist,
          () => open(GroupPage.artist(artist)),
        ),
    if (library.album(song.albumKey) != null)
      MenuAction(
        Icons.album_rounded,
        song.album,
        () => open(GroupPage.album(song.albumKey)),
      ),
    if (platform case final AndroidPlatform platform)
      MenuAction(Icons.share_rounded, l10n.share, () async {
        final shared = await platform.share(song);
        if (!shared && context.mounted) {
          showMessage(context, l10n.noLongerHere);
        }
      }),
    MenuAction(
      Icons.info_outline_rounded,
      l10n.songInfo,
      () => showSongInfo(context, song),
    ),
  ];
}

/// Shows [actions] at the pointer on the desktop and as a sheet on phones.
Future<void> showSongMenu(
  BuildContext context,
  Song song, {
  Offset? at,
  List<MenuAction> extra = const [],
}) async {
  final actions = songActions(context, song, extra: extra);
  if (isDesktop(context) && at != null) {
    final overlay =
        Overlay.of(context, rootOverlay: true).context.findRenderObject()!
            as RenderBox;
    final local = overlay.globalToLocal(at);
    final chosen = await showMenu<MenuAction>(
      context: outsidePlayer(context),
      position: RelativeRect.fromRect(
        local & Size.zero,
        Offset.zero & overlay.size,
      ),
      // Material 3's menu widths
      constraints: const BoxConstraints(minWidth: 112, maxWidth: 280),
      items: [
        for (final action in actions)
          PopupMenuItem(
            value: action,
            child: Row(
              spacing: Space.m,
              children: [
                Icon(action.icon),
                Flexible(
                  child: Text(
                    action.label,
                    locale: songLocale(song),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    chosen?.run();
    return;
  }
  final chosen = await chooseAction(
    context,
    actions,
    locale: songLocale(song),
    header: Padding(
      padding: EdgeInsets.fromLTRB(
        panelInset(context),
        0,
        panelInset(context),
        Space.s,
      ),
      child: Row(
        spacing: Space.l,
        children: [
          CoverBox(song, size: Sizes.listImage),
          Expanded(child: SongText(song)),
        ],
      ),
    ),
  );
  chosen?.run();
}

/// Opens the song menu on a right click or a long press.
class SongMenuRegion extends StatelessWidget {
  const SongMenuRegion({
    super.key,
    required this.song,
    required this.child,
    this.extra = const [],
    this.onLongPress,
  });

  final Song song;
  final Widget child;
  final List<MenuAction> extra;

  /// Done instead of opening the menu on a long press.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    void open(Offset at) => showSongMenu(context, song, at: at, extra: extra);
    void press(Offset at) => onLongPress != null ? onLongPress!() : open(at);
    // The detector counts a right click as a tap, which would keep a screen reader from taking the row as one.
    return Semantics(
      onLongPress: () {
        final box = context.findRenderObject()! as RenderBox;
        press(box.localToGlobal(box.size.center(Offset.zero)));
      },
      child: GestureDetector(
        excludeFromSemantics: true,
        onSecondaryTapUp: (d) => open(d.globalPosition),
        onLongPressStart: (d) {
          unawaited(Feedback.forLongPress(context));
          press(d.globalPosition);
        },
        supportedDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.stylus,
          PointerDeviceKind.trackpad,
        },
        child: child,
      ),
    );
  }
}

class SongMenuButton extends StatelessWidget {
  const SongMenuButton({
    super.key,
    required this.song,
    this.color,
    this.extra = const [],
    this.resting = false,
  });

  final Song song;
  final Color? color;
  final List<MenuAction> extra;

  /// Drawn as just its icon, which looks the same as the button at rest and is much cheaper to build, for the many rows that pass under a dragged scrollbar.
  /// Only for a mouse, which hovers before it clicks and so gets the full button, with its ripple and tooltip, by the time it presses.
  final bool resting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const icon = Icon(Icons.more_vert_rounded);
    final tint = color ?? theme.colorScheme.onSurfaceVariant;
    void open() {
      final box = context.findRenderObject()! as RenderBox;
      showSongMenu(
        context,
        song,
        at: box.localToGlobal(box.size.center(Offset.zero)),
        extra: extra,
      );
    }

    if (resting) {
      return Semantics(
        button: true,
        label: context.l10n.more,
        onTap: open,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: SizedBox.square(
            dimension:
                kMinInteractiveDimension +
                theme.visualDensity.baseSizeAdjustment.dx,
            child: IconTheme.merge(
              data: IconThemeData(color: tint),
              child: icon,
            ),
          ),
        ),
      );
    }
    return IconButton(
      tooltip: context.l10n.more,
      // Every button animates a theme of its own, which adds up over a list
      style: const ButtonStyle(animationDuration: Duration.zero),
      color: tint,
      icon: icon,
      onPressed: open,
    );
  }
}

Future<void> showAddToPlaylist(BuildContext context, List<Song> songs) async {
  final collections = context.read<Collections>();
  final chosen = await showPanel<Object>(
    context,
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PanelTitle(context.l10n.addToPlaylist),
        ListTile(
          leading: const Icon(Icons.add_rounded),
          title: Text(context.l10n.newPlaylist),
          onTap: () => Navigator.pop(context, 'new'),
        ),
        for (final playlist in collections.playlists)
          ListTile(
            leading: const Icon(Icons.queue_music_rounded),
            title: Text(playlist.name),
            onTap: () => Navigator.pop(context, playlist),
          ),
      ],
    ),
  );
  if (chosen == null || !context.mounted) return;
  if (chosen is Playlist) {
    final undo = collections.addToPlaylist(chosen.id, songs);
    showUndo(context, context.l10n.addedTo(chosen.name), undo);
    return;
  }
  final name = await askName(context, title: context.l10n.newPlaylist);
  if (name == null) return;
  collections.createPlaylist(name, songs);
  if (context.mounted) showMessage(context, context.l10n.addedTo(name));
}

Future<void> showSongInfo(BuildContext context, Song song) {
  final open = PageOpener.of(context);
  final stats = context.read<PlayStats>().of(song);
  final last = stats.last;
  final dates = MaterialLocalizations.of(context);
  return showPanel(context, (context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    TableRow row(String label, String value) => TableRow(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(
            end: Space.l,
            bottom: Space.s,
          ),
          child: Text(
            label,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.s),
          child: SelectableText(value),
        ),
      ],
    );
    return Localizations.override(
      context: context,
      locale: songLocale(song),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: panelInset(context)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PanelTitle(song.title, inset: false),
            Table(
              columnWidths: const {0: IntrinsicColumnWidth()},
              children: [
                if (song.artist.isNotEmpty) row(l10n.artist, song.artist),
                if (song.album.isNotEmpty) row(l10n.infoAlbum, song.album),
                if (song.date.isNotEmpty) row(l10n.infoDate, song.date),
                row(l10n.infoLength, formatDuration(song.duration)),
                row(l10n.infoFile, song.path),
                row(
                  l10n.infoPlays,
                  l10n.playsAndSkips(stats.plays, stats.skips),
                ),
                if (last != null)
                  row(
                    l10n.infoLastPlayed,
                    '${dates.formatMediumDate(last)} '
                    '${dates.formatTimeOfDay(TimeOfDay.fromDateTime(last))}',
                  ),
              ],
            ),
            if (song.genres.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Space.s),
                child: Wrap(
                  spacing: Space.s,
                  runSpacing: Space.s,
                  children: [
                    for (final genre in song.genres)
                      ActionChip(
                        label: Text(genre),
                        onPressed: () {
                          Navigator.pop(context);
                          open(GroupPage.genre(genre));
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  });
}
