import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../library/song.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'selection.dart';
import 'song_actions.dart';
import 'theme.dart';
import 'tokens.dart';

class SongRow extends StatefulWidget {
  const SongRow({
    super.key,
    required this.song,
    this.index,
    required this.current,
    required this.playing,
    required this.onTap,
    this.extra = const [],
    this.trailing,
  });

  static const height = Sizes.listItem;

  final Song song;

  /// Its place in a list whose songs can be picked together.
  final int? index;
  final bool current;
  final bool playing;
  final VoidCallback onTap;
  final List<MenuAction> extra;
  final Widget? trailing;

  @override
  State<SongRow> createState() => _SongRowState();
}

class _SongRowState extends State<SongRow> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final colors = Theme.of(context).colorScheme;
    final desktop = isDesktop(context);
    final cover = CoverBox(
      song,
      covers: context.app.covers,
      size: Sizes.listImage,
      radius: Corner.small,
    );
    final index = widget.index;
    final selection = index == null ? null : SelectableSongs.of(context);
    final selecting = selection?.active ?? false;
    final picked = selection?.contains(index!) ?? false;
    final Widget leading;
    if (picked) {
      leading = _Marked(
        cover: cover,
        color: colors.primary,
        child: Icon(Icons.check_rounded, color: colors.onPrimary),
      );
    } else if (!selecting && (widget.current || (_hover && desktop))) {
      // Over a cover, whatever the theme, so dark under light ink.
      leading = _Marked(
        cover: cover,
        color: colors.scrim.withValues(alpha: 0.5),
        child: widget.current
            ? Equalizer(playing: widget.playing)
            : const Icon(Icons.play_arrow_rounded, color: Colors.white),
      );
    } else {
      leading = cover;
    }
    final ink = picked
        ? colors.onPrimaryContainer
        : widget.current
        ? colors.onSecondaryContainer
        : colors.onSurface;
    return SongMenuRegion(
      song: song,
      extra: widget.extra,
      onLongPress: selection == null
          ? null
          : () =>
                selecting ? selection.extend(index!) : selection.toggle(index!),
      child: ListRow(
        color: picked
            ? colors.primaryContainer
            : widget.current
            ? colors.secondaryContainer
            : null,
        onTap: () {
          if (selection != null) {
            final keys = HardwareKeyboard.instance;
            if (keys.isShiftPressed) return selection.extend(index!);
            if (keys.isControlPressed || selecting) {
              return selection.toggle(index!);
            }
          }
          widget.onTap();
        },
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
          SongMenuButton(
            song: song,
            extra: widget.extra,
            resting:
                desktop &&
                !_hover &&
                !_focus &&
                RendererBinding.instance.mouseTracker.mouseIsConnected,
          ),
          ?widget.trailing,
        ],
        child: SongText(song, titleStyle: TextStyle(color: ink)),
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

  final Widget cover;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      cover,
      Container(
        width: Sizes.listImage,
        height: Sizes.listImage,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(Corner.small),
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
    height: Sizes.listItem,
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

/// Three bars that move while music plays.
class Equalizer extends StatefulWidget {
  const Equalizer({super.key, required this.playing});

  final bool playing;

  @override
  State<Equalizer> createState() => _EqualizerState();
}

class _EqualizerState extends State<Equalizer> {
  static const _round = Duration(milliseconds: 1400);

  /// Each step draws the whole window again, so a ticker's every frame would cost far more than the bars are worth.
  static const _step = Duration(milliseconds: 66);

  final _beat = ValueNotifier(0.0);
  Timer? _timer;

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
        TickerMode.valuesOf(context).enabled;
    if (run == (_timer != null)) return;
    _timer?.cancel();
    _timer = run
        ? Timer.periodic(
            _step,
            (_) => _beat.value =
                (_beat.value + _step.inMicroseconds / _round.inMicroseconds) %
                1,
          )
        : null;
  }

  @override
  void dispose() {
    _timer?.cancel();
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
    this.extra,
  });

  final List<Song> songs;
  final bool isLibrary;
  final List<MenuAction> Function(int index)? extra;

  @override
  Widget build(BuildContext context) {
    final player = context.app.player;
    return _NowPlaying(
      builder: (context, current, playing) => SliverFixedExtentList.builder(
        itemExtent: SongRow.height,
        itemCount: songs.length,
        itemBuilder: (context, i) => SongRow(
          song: songs[i],
          index: i,
          current: songs[i].path == current,
          playing: playing,
          extra: extra?.call(i) ?? const [],
          onTap: () => player.playSongs(songs, start: i, isLibrary: isLibrary),
        ),
      ),
    );
  }
}

/// Rebuilds only when the song or the playing state changes.
class _NowPlaying extends StatefulWidget {
  const _NowPlaying({required this.builder});

  final Widget Function(BuildContext context, String? path, bool playing)
  builder;

  @override
  State<_NowPlaying> createState() => _NowPlayingState();
}

class _NowPlayingState extends State<_NowPlaying> {
  late final _player = context.app.player;
  late String? _path = _player.song?.path;
  late bool _playing = _player.playing;

  @override
  void initState() {
    super.initState();
    _player.addListener(_update);
  }

  void _update() {
    final path = _player.song?.path;
    if (path == _path && _player.playing == _playing) return;
    setState(() {
      _path = path;
      _playing = _player.playing;
    });
  }

  @override
  void dispose() {
    _player.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _path, _playing);
}
