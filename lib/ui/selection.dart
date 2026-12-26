import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/collections.dart';
import '../model/song.dart';
import '../playback/player.dart';
import 'above_player.dart';
import 'accent.dart';
import 'frozen.dart';
import 'l10n.dart';
import 'menu.dart';
import 'messages.dart';
import 'song_menu.dart';
import 'tokens.dart';

/// The songs of one list picked to act on together, by their place in it, since a playlist may hold a song twice.
class SongSelection extends ChangeNotifier {
  SongSelection._();

  /// Only one list is picked from at a time, so that going back can clear it.
  static SongSelection? _active;

  /// Whether some list is being picked from, for bars the selection's own bar takes the place of.
  static final picking = ValueNotifier(false);

  /// Clears the selection in use, if any.
  static void clearActive() => _active?.clear();

  final _picked = SplayTreeSet<int>();
  int? _anchor;

  bool get active => _picked.isNotEmpty;
  int get length => _picked.length;
  bool contains(int index) => _picked.contains(index);
  Iterable<int> get indices => _picked;

  void toggle(int index) {
    if (_picked.remove(index)) {
      // Extending from here, or from before it, would pick it again
      _anchor = null;
    } else {
      _picked.add(index);
      _anchor = index;
    }
    _changed();
  }

  /// Picks everything from the last picked song to [index].
  void extend(int index) {
    final from = _anchor ?? index;
    for (
      var i = from < index ? from : index;
      i <= (from < index ? index : from);
      i++
    ) {
      _picked.add(i);
    }
    _anchor = index;
    _changed();
  }

  void pickAll(int count) {
    _picked.addAll(Iterable.generate(count));
    _changed();
  }

  void clear() {
    if (_picked.isEmpty) return;
    _picked.clear();
    _anchor = null;
    _changed();
  }

  void _changed() {
    if (active) {
      if (!identical(_active, this)) _active?.clear();
      _active = this;
    } else if (identical(_active, this)) {
      _active = null;
    }
    _showPicking();
    notifyListeners();
  }

  /// [picking] is watched outside the lists, which may be in the middle of building or unmounting when they change.
  static void _showPicking() {
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.idle ||
        scheduler.schedulerPhase == SchedulerPhase.postFrameCallbacks) {
      picking.value = _active != null;
    } else {
      scheduler.addPostFrameCallback((_) => picking.value = _active != null);
    }
  }

  @override
  void dispose() {
    if (identical(_active, this)) {
      _active = null;
      _showPicking();
    }
    super.dispose();
  }
}

/// What the bar over a list being picked from covers of its end.
const selectionInset = Space.l + Sizes.bar;

/// Ends a list of songs clear of whatever covers the bottom of the screen.
class SongsEnd extends StatelessWidget {
  const SongsEnd({super.key});

  @override
  Widget build(BuildContext context) {
    final picking = SelectableSongs.of(context)?.active ?? false;
    return SliverPadding(
      padding: EdgeInsets.only(
        bottom: bottomInset(context) + (picking ? selectionInset : 0),
      ),
    );
  }
}

class _Scope extends InheritedNotifier<SongSelection> {
  const _Scope({required SongSelection selection, required super.child})
    : super(notifier: selection);
}

/// Lets the songs below be picked by a long press, or Ctrl and Shift clicks, and shows what can be done with them.
class SelectableSongs extends StatefulWidget {
  const SelectableSongs({
    super.key,
    required this.songs,
    this.playlist,
    this.refs,
    required this.child,
  });

  final List<Song> songs;

  /// The playlist the songs are in, which can then remove them.
  final int? playlist;
  final List<PlaylistEntry>? refs;
  final Widget child;

  static SongSelection? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Scope>()?.notifier;

  @override
  State<SelectableSongs> createState() => _SelectableSongsState();
}

class _SelectableSongsState extends State<SelectableSongs> {
  final _selection = SongSelection._();
  final _portal = OverlayPortalController()..show();

  @override
  void didUpdateWidget(SelectableSongs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.songs, oldWidget.songs)) _selection.clear();
  }

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Scope(
    selection: _selection,
    child: ListenableBuilder(
      listenable: _selection,
      builder: (context, child) => PopScope(
        canPop: !_selection.active,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _selection.clear();
        },
        child: child!,
      ),
      // Above the page, which may float bars of its own over the list.
      child: OverlayPortal.overlayChildLayoutBuilder(
        controller: _portal,
        overlayChildBuilder: (context, info) {
          final area = MatrixUtils.transformRect(
            info.childPaintTransform,
            Offset.zero & info.childSize,
          );
          // A page scaled away in a transition has no area
          final margin = WindowClass.of(area.width).margin;
          if (!area.isFinite || area.width < 2 * margin) {
            return const SizedBox.shrink();
          }
          return Positioned(
            left: area.left + margin,
            width: area.width - 2 * margin,
            bottom:
                info.overlaySize.height -
                area.bottom +
                bottomInset(context) +
                Space.l,
            child: _SelectionBar(
              selection: _selection,
              songs: widget.songs,
              playlist: widget.playlist,
              refs: widget.refs,
            ),
          );
        },
        child: widget.child,
      ),
    ),
  );
}

/// What can be done with the songs picked, while there are any.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.selection,
    required this.songs,
    this.playlist,
    this.refs,
  });

  final SongSelection selection;
  final List<Song> songs;
  final int? playlist;
  final List<PlaylistEntry>? refs;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: selection,
    builder: (context, _) {
      final shown = selection.active;
      const motion = Durations.short4;
      return IgnorePointer(
        ignoring: !shown,
        child: AnimatedSlide(
          duration: motion,
          curve: Curves.easeOutCubic,
          offset: shown ? Offset.zero : const Offset(0, 0.5),
          child: AnimatedOpacity(
            duration: motion,
            opacity: shown ? 1 : 0,
            // Material 3 Expressive's vibrant floating toolbar, no wider than a compact window.
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Still(
                  still: !shown,
                  child: Accent(
                    child: _SelectionTools(
                      selection: selection,
                      songs: songs,
                      playlist: playlist,
                      refs: refs,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _SelectionTools extends StatelessWidget {
  const _SelectionTools({
    required this.selection,
    required this.songs,
    required this.playlist,
    required this.refs,
  });

  final SongSelection selection;
  final List<Song> songs;
  final int? playlist;
  final List<PlaylistEntry>? refs;

  List<Song> get _picked => [
    for (final i in selection.indices)
      if (i < songs.length) songs[i],
  ];

  void _done(BuildContext context, String message, [VoidCallback? undo]) {
    selection.clear();
    undo == null
        ? showMessage(context, message)
        : showUndo(context, message, undo);
  }

  @override
  Widget build(BuildContext context) {
    final collections = context.read<Collections>();
    final player = context.read<PlayerController>();
    final l10n = context.l10n;
    final playlist = this.playlist;
    final refs = this.refs;
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primaryContainer,
      elevation: 6,
      shape: const StadiumBorder(),
      child: Container(
        height: Sizes.bar,
        padding: const EdgeInsets.symmetric(horizontal: Space.s),
        child: IconTheme(
          data: IconThemeData(color: colors.onPrimaryContainer),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Room for the count beside six buttons
              final roomy = constraints.maxWidth >= 7 * Sizes.target;
              void pickAll() => selection.pickAll(songs.length);
              return Row(
                children: [
                  IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .closeButtonTooltip,
                    onPressed: selection.clear,
                    icon: const Icon(Icons.close_rounded),
                  ),
                  Expanded(
                    child: Text(
                      l10n.selectedCount(selection.length),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium!.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                  if (roomy)
                    IconButton(
                      tooltip: l10n.selectAll,
                      onPressed: pickAll,
                      icon: const Icon(Icons.select_all_rounded),
                    ),
                  IconButton(
                    tooltip: l10n.playNext,
                    onPressed: () {
                      player.playNext(_picked);
                      _done(context, l10n.playsNext);
                    },
                    icon: const Icon(Icons.playlist_play_rounded),
                  ),
                  IconButton(
                    tooltip: l10n.addToQueue,
                    onPressed: () {
                      final picked = _picked;
                      player.addToQueue(picked);
                      _done(context, l10n.addedSongsToQueue(picked.length));
                    },
                    icon: const Icon(Icons.queue_music_rounded),
                  ),
                  IconButton(
                    tooltip: l10n.addToPlaylist,
                    onPressed: () {
                      final picked = _picked;
                      selection.clear();
                      showAddToPlaylist(context, picked);
                    },
                    icon: const Icon(Icons.playlist_add_rounded),
                  ),
                  MenuButton(
                    tooltip: l10n.more,
                    icon: Icons.more_vert_rounded,
                    items: [
                      if (!roomy)
                        MenuAction(
                          Icons.select_all_rounded,
                          l10n.selectAll,
                          pickAll,
                        ),
                      MenuAction(Icons.play_arrow_rounded, l10n.play, () {
                        player.playSongs(_picked);
                        selection.clear();
                      }),
                      MenuAction(
                        Icons.favorite_border_rounded,
                        l10n.addToFavorites,
                        () {
                          final picked = _picked;
                          _done(
                            context,
                            l10n.addedFavorites(picked.length),
                            collections.addFavorites(picked),
                          );
                        },
                      ),
                      if (playlist != null && refs != null)
                        MenuAction(
                          Icons.remove_circle_outline_rounded,
                          l10n.removeFromPlaylist,
                          () => _done(
                            context,
                            l10n.removedFromPlaylist,
                            collections.removeFromPlaylist(playlist, {
                              for (final i in selection.indices)
                                if (i < refs.length) refs[i],
                            }),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
