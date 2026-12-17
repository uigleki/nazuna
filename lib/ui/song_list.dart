import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../library/song.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'selection.dart';
import 'song_actions.dart';
import 'theme.dart';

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

  static const height = 66.0;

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
    final cover = CoverBox(song, covers: context.app.covers, size: 50);
    final index = widget.index;
    final selection = index == null ? null : SelectableSongs.of(context);
    final selecting = selection?.active ?? false;
    final picked = selection?.contains(index!) ?? false;
    return SongMenuRegion(
      song: song,
      extra: widget.extra,
      onLongPress: selection == null ? null : () => selection.toggle(index!),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Material(
          color: picked
              ? colors.primaryContainer
              : widget.current
              ? colors.secondaryContainer
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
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
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Row(
                children: [
                  if (picked)
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        cover,
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            color: colors.onPrimary,
                          ),
                        ),
                      ],
                    )
                  else if (!selecting &&
                      (widget.current || (_hover && desktop)))
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        cover,
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: Colors.black45,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: widget.current
                              ? Equalizer(playing: widget.playing)
                              : const Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.white,
                                ),
                        ),
                      ],
                    )
                  else
                    cover,
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 5,
                    child: SongText(
                      song,
                      titleStyle: TextStyle(
                        color: picked
                            ? colors.onPrimaryContainer
                            : widget.current
                            ? colors.onSecondaryContainer
                            : colors.onSurface,
                        fontWeight: widget.current ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
                  if (desktop) ...[
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 4,
                      child: Text(
                        song.album,
                        locale: songLocale(song),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      formatDuration(song.duration),
                      style: TextStyle(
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
              ),
            ),
          ),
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

class _EqualizerState extends State<Equalizer>
    with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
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
    final run = widget.playing && !MediaQuery.disableAnimationsOf(context);
    if (run == _beat.isAnimating) return;
    run ? _beat.repeat() : _beat.stop();
  }

  @override
  void dispose() {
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

  final Animation<double> beat;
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
