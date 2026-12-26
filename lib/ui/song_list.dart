import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../artwork/artwork.dart';
import '../artwork/covers.dart';
import '../library/song.dart';
import '../playback/player.dart';
import 'accent.dart';
import 'cover_box.dart';
import 'frozen.dart';
import 'menu.dart';
import 'motion.dart';
import 'selection.dart';
import 'song_actions.dart';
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
            ? Equalizer(playing: playing)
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

/// A Material 3 list item with two lines: a 56 dp image, the text, and what follows it, filling [color] in a rounded shape inset from the edges when it stands out.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.leading,
    required this.child,
    required this.onTap,
    this.trailing = const [],
    this.color,
    this.onHover,
    this.onFocusChange,
  });

  final Widget leading;
  final Widget child;
  final VoidCallback onTap;
  final List<Widget> trailing;
  final Color? color;
  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onFocusChange;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: SongRow.heightOf(context),
    // The leading image starts at the window margin
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal:
            WindowClass.of(MediaQuery.sizeOf(context).width).margin - Space.s,
      ),
      child: Material(
        color: color ?? Colors.transparent,
        borderRadius: BorderRadius.circular(Corner.large),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onHover: onHover,
          onFocusChange: onFocusChange,
          // The inset and these make Material's 16 dp before the image, and 24 dp after the last icon, whose button pads it by 12.
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.s,
              end: Space.xs,
            ),
            child: Row(
              children: [
                leading,
                const SizedBox(width: Space.l),
                Expanded(flex: 5, child: child),
                if (trailing.isNotEmpty) const SizedBox(width: Space.l),
                ...trailing,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A grid of [CoverTile]s, with more columns in a wider window.
class CoverGrid extends StatelessWidget {
  const CoverGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });

  final int itemCount;

  /// Builds an item with a cover of the size [side].
  final Widget Function(BuildContext context, int i, double side) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final text =
        Space.s +
        context.lineHeight(context.text.titleSmall!) +
        context.lineHeight(context.text.bodyMedium!) +
        Space.s;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final window = WindowClass.of(constraints.crossAxisExtent);
        final gap = window.margin;
        final columns = window.index + 2;
        final width = constraints.crossAxisExtent - gap * 2;
        final side = (width - gap * (columns - 1)) / columns;
        return SliverPadding(
          padding: EdgeInsets.fromLTRB(gap, Space.s, gap, 0),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: gap,
              mainAxisSpacing: Space.s,
              mainAxisExtent: side + text,
            ),
            itemCount: itemCount,
            itemBuilder: (context, i) => itemBuilder(context, i, side),
          ),
        );
      },
    );
  }
}

/// A large cover over two lines of text, filling [color] when it stands out.
class CoverTile extends StatelessWidget {
  const CoverTile({
    super.key,
    required this.cover,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.locale,
    this.centered = false,
    this.color,
    this.inset = false,
    this.onHover,
    this.onFocusChange,
    this.trailing,
  });

  final Widget cover;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Locale? locale;
  final bool centered;
  final Color? color;

  /// Whether the text keeps clear of the edges of [color].
  final bool inset;
  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onFocusChange;

  /// Beside the text.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    Widget line(String text, TextStyle style) => Padding(
      padding: EdgeInsets.symmetric(horizontal: inset ? Space.s : 0),
      child: Text(
        text,
        locale: locale,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
    final text = Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        line(title, context.text.titleSmall!),
        line(
          subtitle,
          context.text.bodyMedium!.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    return Material(
      color: color ?? Colors.transparent,
      borderRadius: BorderRadius.circular(Corner.medium),
      child: InkWell(
        onTap: onTap,
        onHover: onHover,
        onFocusChange: onFocusChange,
        borderRadius: BorderRadius.circular(Corner.medium),
        child: Column(
          crossAxisAlignment: centered
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            cover,
            const SizedBox(height: Space.s),
            if (trailing case final trailing?)
              Row(
                children: [
                  Expanded(child: text),
                  trailing,
                ],
              )
            else
              text,
          ],
        ),
      ),
    );
  }
}

/// Three bars that move while music plays.
class Equalizer extends StatefulWidget {
  const Equalizer({super.key, required this.playing});

  final bool playing;

  @override
  State<Equalizer> createState() => _EqualizerState();
}

class _EqualizerState extends State<Equalizer> {
  static const _round = Duration(milliseconds: 1400);

  static const _step = Duration(milliseconds: 66);

  final _beat = ValueNotifier(0.0);
  late final _ticker = SlowTicker(
    () => _beat.value =
        (_beat.value + _step.inMicroseconds / _round.inMicroseconds) % 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(Equalizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  void _update() {
    final run =
        widget.playing &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        !Still.of(context);
    _ticker.step = run ? _step : null;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _EqualizerPainter(_beat, widget.playing)),
  );
}

class _EqualizerPainter extends CustomPainter {
  _EqualizerPainter(this.beat, this.playing) : super(repaint: beat);

  final ValueListenable<double> beat;
  final bool playing;

  static double _height(double t) => 5 + 13 * (1 - (2 * (t % 1) - 1).abs());

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final (i, speed) in const [2, 3, 2].indexed) {
      final h = playing ? _height(beat.value * speed + i * 0.31) : 5.0;
      final x = size.width / 2 + (i - 1) * 8;
      canvas.drawLine(
        Offset(x, size.height / 2 - h / 2),
        Offset(x, size.height / 2 + h / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_EqualizerPainter oldDelegate) =>
      playing != oldDelegate.playing;
}

/// A sliver of songs that plays from the tapped one.
class SongSliver extends StatelessWidget {
  const SongSliver({
    super.key,
    required this.songs,
    this.isLibrary = false,
    this.grid = false,
  });

  final List<Song> songs;
  final bool isLibrary;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final covers = context.read<Covers>();
    Widget item(BuildContext context, int i, [double? side]) {
      covers.readAround(
        context,
        songs,
        i,
        (song) => song,
        side: side ?? Sizes.listImage,
      );
      return SongRow(
        song: songs[i],
        index: i,
        side: side,
        onTap: () => player.playSongs(songs, start: i, isLibrary: isLibrary),
      );
    }

    return grid
        ? CoverGrid(itemCount: songs.length, itemBuilder: item)
        : SliverFixedExtentList.builder(
            itemExtent: SongRow.heightOf(context),
            itemCount: songs.length,
            itemBuilder: item,
          );
  }
}
