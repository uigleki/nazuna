import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/collections.dart';
import '../library/library.dart';
import '../library/song.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'l10n.dart';
import 'pages.dart';
import 'sheet_layout.dart';
import 'theme.dart';

bool isDesktop(BuildContext context) =>
    sheetModeFor(MediaQuery.sizeOf(context)) == SheetMode.desktop;

/// Opens pages from anywhere, including from the player above them.
class PageOpener extends InheritedWidget {
  const PageOpener({super.key, required this.open, required super.child});

  final void Function(Widget page) open;

  static void Function(Widget page) of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PageOpener>()!.open;

  @override
  bool updateShouldNotify(PageOpener oldWidget) => false;
}

void showMessage(BuildContext context, String text, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
        width: isDesktop(context) ? 420 : null,
        margin: isDesktop(context)
            ? null
            : EdgeInsets.fromLTRB(
                12,
                0,
                12,
                SheetLayout.inset(MediaQuery.sizeOf(context), 0) + 56,
              ),
        duration: const Duration(seconds: 4),
        persist: false,
        action: action,
      ),
    );
}

void showUndo(BuildContext context, String text, VoidCallback undo) =>
    showMessage(
      context,
      text,
      action: SnackBarAction(label: context.l10n.undo, onPressed: undo),
    );

/// A bottom sheet on phones and a dialog on the desktop.
Future<T?> showPanel<T>(BuildContext context, WidgetBuilder builder) {
  if (isDesktop(context)) {
    return showDialog<T>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.only(top: 24),
            child: SingleChildScrollView(child: builder(context)),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: SingleChildScrollView(child: builder(context)),
    ),
  );
}

Future<String?> askName(
  BuildContext context, {
  required String title,
  String initial = '',
}) {
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  return showDialog<String>(
    context: context,
    builder: (context) {
      void done() {
        final name = controller.text.trim();
        if (name.isNotEmpty) Navigator.pop(context, name);
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: context.l10n.name),
          onSubmitted: (_) => done(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(onPressed: done, child: Text(context.l10n.save)),
        ],
      );
    },
  );
}

/// A title over an artist, in the glyphs of the song's language.
class SongText extends StatelessWidget {
  const SongText(
    this.song, {
    super.key,
    this.titleStyle,
    this.artistStyle,
    this.showArtist = true,
  });

  final Song song;
  final TextStyle? titleStyle;
  final TextStyle? artistStyle;
  final bool showArtist;

  @override
  Widget build(BuildContext context) {
    final locale = songLocale(song);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          song.title,
          locale: locale,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w500,
          ).merge(titleStyle),
        ),
        if (showArtist && song.artist.isNotEmpty)
          Text(
            song.artist,
            locale: locale,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ).merge(artistStyle),
          ),
      ],
    );
  }
}

/// One entry of a song menu.
class MenuAction {
  const MenuAction(this.icon, this.label, this.run);

  final IconData icon;
  final String label;
  final VoidCallback run;
}

List<MenuAction> songActions(
  BuildContext context,
  Song song, {
  List<MenuAction> extra = const [],
}) {
  final app = context.app;
  final open = PageOpener.of(context);
  final favorite = app.collections.isFavorite(song);
  final l10n = context.l10n;
  return [
    MenuAction(Icons.playlist_play_rounded, l10n.playNext, () {
      app.player.playNext([song]);
      showMessage(context, l10n.playsNext);
    }),
    MenuAction(Icons.queue_music_rounded, l10n.addToQueue, () {
      app.player.addToQueue([song]);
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
        final undo = app.collections.toggleFavorite(song);
        if (favorite) showUndo(context, l10n.removedFromFavorites, undo);
      },
    ),
    ...extra,
    for (final artist in song.artists)
      MenuAction(
        Icons.person_rounded,
        artist,
        () => open(GroupPage.artist(artist)),
      ),
    if (song.album.isNotEmpty)
      MenuAction(
        Icons.album_rounded,
        song.album,
        () => open(GroupPage.album(song.albumKey)),
      ),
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
      context: context,
      useRootNavigator: true,
      position: RelativeRect.fromRect(
        local & Size.zero,
        Offset.zero & overlay.size,
      ),
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
      items: [
        for (final action in actions)
          PopupMenuItem(
            value: action,
            height: 42,
            child: Row(
              spacing: 14,
              children: [
                Icon(action.icon, size: 20),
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
  final chosen = await showPanel<MenuAction>(
    context,
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Row(
            spacing: 14,
            children: [
              CoverBox(song, covers: context.app.covers, size: 50),
              Expanded(child: SongText(song)),
            ],
          ),
        ),
        for (final action in actions)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: Icon(action.icon),
            title: Text(
              action.label,
              locale: songLocale(song),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => Navigator.pop(context, action),
          ),
        const SizedBox(height: 12),
      ],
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
  Widget build(BuildContext context) => GestureDetector(
    onSecondaryTapUp: (d) =>
        showSongMenu(context, song, at: d.globalPosition, extra: extra),
    onLongPressStart: (d) => onLongPress != null
        ? onLongPress!()
        : showSongMenu(context, song, at: d.globalPosition, extra: extra),
    supportedDevices: const {
      PointerDeviceKind.touch,
      PointerDeviceKind.mouse,
      PointerDeviceKind.stylus,
      PointerDeviceKind.trackpad,
    },
    child: child,
  );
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

  /// Drawn as just its icon, which looks the same as the button at rest and
  /// is much cheaper to build, for the many rows that pass under a dragged
  /// scrollbar. Only for a mouse, which hovers before it clicks and so gets
  /// the full button, with its ripple and tooltip, by the time it presses.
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
      color: tint,
      icon: icon,
      onPressed: open,
    );
  }
}

Future<void> showAddToPlaylist(BuildContext context, List<Song> songs) async {
  final collections = context.app.collections;
  final chosen = await showPanel<Object>(
    context,
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          title: Text(
            context.l10n.addToPlaylist,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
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
        const SizedBox(height: 12),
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
  final stats = context.app.stats.of(song);
  final last = stats.last;
  final dates = MaterialLocalizations.of(context);
  return showPanel(context, (context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
    return Localizations.override(
      context: context,
      locale: songLocale(song),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(song.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            if (song.artist.isNotEmpty) row(l10n.infoArtist, song.artist),
            if (song.album.isNotEmpty) row(l10n.infoAlbum, song.album),
            if (song.date.isNotEmpty) row(l10n.infoDate, song.date),
            row(l10n.infoLength, formatDuration(song.duration)),
            row(l10n.infoFile, song.path),
            row(l10n.infoPlays, l10n.playsAndSkips(stats.plays, stats.skips)),
            if (last != null)
              row(
                l10n.infoLastPlayed,
                '${dates.formatMediumDate(last)} '
                '${dates.formatTimeOfDay(TimeOfDay.fromDateTime(last))}',
              ),
            if (song.genres.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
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

/// The songs a stored list points at, without the ones that are gone.
List<(SongRef, Song)> resolveAll(Library library, List<SongRef> refs) => [
  for (final ref in refs)
    if (library.resolve(ref) case final song?) (ref, song),
];
