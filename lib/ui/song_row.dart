import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../artwork/artwork.dart';
import '../library/song.dart';
import '../playback/player.dart';
import 'accent.dart';
import 'cover_box.dart';
import 'cover_grid.dart';
import 'equalizer_bars.dart';
import 'list_row.dart';
import 'menu.dart';
import 'player/sheet_layout.dart';
import 'selection.dart';
import 'song_menu.dart';
import 'song_text.dart';
import 'theme.dart';
import 'tint.dart';
import 'tokens.dart';

class SongRow extends StatefulWidget {
  const SongRow({
    super.key,
    required this.song,
    this.index,
    required this.onTap,
    this.extra = const [],
    this.trailing,
    this.side,
  });

  /// A list item's height, or what its two lines need where the text is larger.
  static double heightOf(BuildContext context) => math.max(
    Sizes.listItem,
    context.lineHeight(context.text.bodyLarge!) +
        context.lineHeight(context.text.bodyMedium!) +
        Space.s,
  );

  final Song song;

  /// Its place in a list whose songs can be picked together.
  final int? index;
  final VoidCallback onTap;
  final List<MenuAction> extra;
  final Widget? trailing;

  /// The size of its cover in a grid, or null in a list.
  final double? side;

  @override
  State<SongRow> createState() => _SongRowState();
}

class _SongRowState extends State<SongRow> {
  bool _hover = false;
  bool _focus = false;
  late final _player = context.read<PlayerController>();
  late final _artwork = context.read<ArtworkController>();
  late var _now = _look();
  late var _cover = _artwork.colors;

  /// Whether the song is the current one, and playing as such.
  (bool current, bool playing) _look() {
    final current = _player.song?.path == widget.song.path;
    return (current, current && _player.playing);
  }

  @override
  void initState() {
    super.initState();
    _player.addListener(_update);
    _artwork.addListener(_recolor);
  }

  @override
  void didUpdateWidget(SongRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _now = _look();
  }

  void _update() {
    final now = _look();
    if (now != _now) setState(() => _now = now);
  }

  void _recolor() {
    if (identical(_cover, _artwork.colors)) return;
    _cover = _artwork.colors;
    if (_now.$1) setState(() {});
  }

  @override
  void dispose() {
    _player.removeListener(_update);
    _artwork.removeListener(_recolor);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final (current, playing) = _now;
    final colors = Theme.of(context).colorScheme;
    final desktop = isDesktop(context);
    final side = widget.side;
    final cover = CoverBox(
      song,
      size: side ?? Sizes.listImage,
      radius: side == null ? Corner.small : Corner.medium,
    );
    final index = widget.index;
    final selection = index == null ? null : SelectableSongs.of(context);
    final selecting = selection?.active ?? false;
    final picked = selection?.contains(index!) ?? false;
    final Widget leading;
    if (picked) {
      leading = Accent.builder(
        builder: (context) {
          final colors = Theme.of(context).colorScheme;
          return _Marked(
            cover: cover,
            color: colors.primary,
            child: Icon(Icons.check_rounded, color: colors.onPrimary),
          );
        },
      );
    } else if (!selecting && (current || (_hover && desktop))) {
      // Over a cover, whatever the theme, so dark under light ink.
      leading = _Marked(
        cover: cover,
        color: colors.scrim.withValues(alpha: 0.5),
        child: current
            ? EqualizerBars(playing: playing)
            : const Icon(Icons.play_arrow_rounded, color: Colors.white),
      );
    } else {
      leading = cover;
    }
    final playingColors = _cover.scheme(colors.brightness);
    final lit = picked || current;
    final fill = picked
        ? colors.primaryContainer
        : playingColors.secondaryContainer;
    void onTap() {
      if (selection != null) {
        final keys = HardwareKeyboard.instance;
        if (keys.isShiftPressed) return selection.extend(index!);
        if (keys.isControlPressed || selecting) {
          return selection.toggle(index!);
        }
      }
      widget.onTap();
    }

    final menu = SongMenuButton(
      song: song,
      extra: widget.extra,
      resting:
          desktop &&
          !_hover &&
          !_focus &&
          RendererBinding.instance.mouseTracker.mouseIsConnected,
    );
    return SongMenuRegion(
      song: song,
      extra: widget.extra,
      onLongPress: selection == null
          ? null
          : () =>
                selecting ? selection.extend(index!) : selection.toggle(index!),
      child: Tint(
        // Another song in this place has nothing to fade from
        key: ValueKey(song.path),
        scheme: current && !picked ? playingColors : colors,
        color: lit ? fill : fill.withValues(alpha: 0),
        builder: (context, color) {
          return side != null
              ? CoverTile(
                  cover: leading,
                  title: song.title,
                  subtitle: song.artist,
                  locale: songLocale(song),
                  color: color,
                  inset: lit,
                  onTap: onTap,
                  onHover: (v) => setState(() => _hover = v),
                  onFocusChange: (v) => setState(() => _focus = v),
                  trailing: menu,
                )
              : ListRow(
                  color: color,
                  onTap: onTap,
                  onHover: (v) => setState(() => _hover = v),
                  onFocusChange: (v) => setState(() => _focus = v),
                  leading: leading,
                  trailing: [
                    if (desktop) ...[
                      Expanded(
                        flex: 4,
                        child: Text(
                          song.album,
                          locale: songLocale(song),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyMedium!.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.l),
                      Text(
                        formatDuration(song.duration),
                        style: context.text.bodyMedium!.copyWith(
                          color: colors.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    menu,
                    ?widget.trailing,
                  ],
                  child: SongText(song),
                );
        },
      ),
    );
  }
}

/// A cover under a sign of what it stands for.
class _Marked extends StatelessWidget {
  const _Marked({
    required this.cover,
    required this.color,
    required this.child,
  });

  final CoverBox cover;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      cover,
      Container(
        width: cover.size,
        height: cover.size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(cover.radius),
        ),
        child: Center(
          child: SizedBox.square(dimension: Sizes.icon, child: child),
        ),
      ),
    ],
  );
}
