import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../artwork/artwork.dart';
import '../data/collections.dart';
import '../data/stats.dart';
import '../data/updates.dart';
import '../library/library.dart';
import '../library/song.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import 'accent.dart';
import 'cover_box.dart';
import 'l10n.dart';
import 'menu.dart';
import 'pages.dart';
import 'player/sheet_layout.dart';
import 'selection.dart';
import 'theme.dart';
import 'tokens.dart';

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

void showMessage(
  BuildContext context,
  String text, {
  (String label, VoidCallback run)? action,
}) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
        // Material 3's narrowest snack bar on the desktop.
        width: isDesktop(context) ? 344 : null,
        margin: isDesktop(context)
            ? null
            : EdgeInsets.fromLTRB(
                WindowClass.compact.margin,
                0,
                WindowClass.compact.margin,
                SheetLayout.inset(MediaQuery.sizeOf(context), 0) +
                    (SongSelection.picking.value ? selectionInset : 0) +
                    Space.s,
              ),
        persist: false,
        action: action == null
            ? null
            : SnackBarAction(
                label: action.$1,
                textColor: context
                    .read<ArtworkController>()
                    .colors
                    .scheme(Theme.of(context).brightness)
                    .inversePrimary,
                onPressed: action.$2,
              ),
      ),
    );
}

Future<void> openLatestRelease() =>
    launchUrl(Uri.parse('https://$sourcePage/releases/latest'));

void showUndo(BuildContext context, String text, VoidCallback undo) =>
    showMessage(context, text, action: (context.l10n.undo, undo));

/// Opens what [context] asks for in the theme of the app, even from the player, whose own knows no pure black.
BuildContext _outsidePlayer(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).context;

/// A bottom sheet on phones and a dialog on the desktop.
Future<T?> showPanel<T>(BuildContext context, WidgetBuilder builder) {
  if (isDesktop(context)) {
    return showDialog<T>(
      context: _outsidePlayer(context),
      builder: (context) => Dialog(
        // Material 3's widest basic dialog
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.only(top: Space.xl),
            child: _panelBody(context, builder),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: _outsidePlayer(context),
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: _panelBody(context, builder),
    ),
  );
}

/// The inset of what a panel holds: a dialog's on the desktop, and the window margin of a phone in a sheet.
double panelInset(BuildContext context) =>
    isDesktop(context) ? Space.xl : WindowClass.compact.margin;

Widget _panelBody(BuildContext context, WidgetBuilder builder) {
  final inset = panelInset(context);
  return ListTileTheme.merge(
    contentPadding: EdgeInsets.symmetric(horizontal: inset),
    child: SingleChildScrollView(
      padding: EdgeInsets.only(bottom: inset),
      child: Accent.builder(builder: builder),
    ),
  );
}

/// A panel's headline: a dialog's, or a sheet's title.
class PanelTitle extends StatelessWidget {
  const PanelTitle(this.text, {super.key, this.inset = true});

  final String text;

  /// Whether it keeps the panel's inset, or its parent already does.
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final side = inset ? panelInset(context) : 0.0;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(side, 0, side, Space.l),
      child: Text(
        text,
        style: isDesktop(context)
            ? context.text.headlineSmall
            : context.text.titleLarge,
      ),
    );
  }
}

Future<String?> askName(
  BuildContext context, {
  required String title,
  String initial = '',
}) => showField(
  context,
  FieldDialog(
    title: title,
    label: context.l10n.name,
    action: context.l10n.save,
    initial: initial,
    parse: (text) => text.trim().isEmpty ? null : text.trim(),
  ),
);

/// Shows [dialog], and returns what was entered.
Future<T?> showField<T extends Object>(
  BuildContext context,
  FieldDialog<T> dialog,
) => showDialog(context: _outsidePlayer(context), builder: (_) => dialog);

/// A dialog that asks for one thing, and closes with it.
class FieldDialog<T extends Object> extends StatefulWidget {
  const FieldDialog({
    super.key,
    required this.title,
    required this.label,
    required this.action,
    required this.parse,
    this.initial = '',
    this.keyboardType,
    this.formatters,
  });

  final String title;
  final String label;

  /// What the button that takes the answer says.
  final String action;

  /// What the text stands for, or null while it is no answer.
  final T? Function(String text) parse;
  final String initial;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;

  @override
  State<FieldDialog<T>> createState() => _FieldDialogState<T>();
}

class _FieldDialogState<T extends Object> extends State<FieldDialog<T>> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final answer = widget.parse(_text.text);
    if (answer != null) Navigator.pop(context, answer);
  }

  @override
  Widget build(BuildContext context) => Accent(
    child: AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: widget.keyboardType,
        inputFormatters: widget.formatters,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(onPressed: _done, child: Text(widget.action)),
      ],
    ),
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
          style: context.text.bodyLarge!.merge(titleStyle),
        ),
        if (showArtist && song.artist.isNotEmpty)
          Text(
            song.artist,
            locale: locale,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium!
                .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)
                .merge(artistStyle),
          ),
      ],
    );
  }
}

List<MenuAction> songActions(
  BuildContext context,
  Song song, {
  List<MenuAction> extra = const [],
}) {
  final collections = context.read<Collections>();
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
      context: _outsidePlayer(context),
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
        onLongPressStart: (d) => press(d.globalPosition),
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

/// The songs a playlist holds, without the ones that are gone.
List<(PlaylistEntry, Song)> resolveAll(
  Library library,
  List<PlaylistEntry> refs,
) => [
  for (final ref in refs)
    if (library.byId(ref.songId) case final song?) (ref, song),
];
