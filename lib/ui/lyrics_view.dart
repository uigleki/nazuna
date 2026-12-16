import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../library/lyrics.dart';
import '../library/song.dart';
import '../library/tags.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import 'motion.dart';
import 'theme.dart';

/// Loads the lyrics of whatever is playing.
class LyricsController extends ChangeNotifier {
  LyricsController(this._player, this._platform) {
    _player.addListener(_update);
    _update();
  }

  final PlayerController _player;
  final AppPlatform _platform;
  Song? _song;
  Lyrics? _lyrics;

  /// The song [lyrics] belongs to.
  Song? get song => _song;
  Lyrics? get lyrics => _lyrics;

  void _update() {
    final song = _player.song;
    if (song?.signature == _song?.signature) return;
    _song = song;
    _lyrics = null;
    notifyListeners();
    if (song != null) unawaited(_load(song));
  }

  /// Reads them again, after the lyrics folder was chosen.
  void reload() {
    _song = null;
    _update();
  }

  Future<void> _load(Song song) async {
    Lyrics? lyrics;
    try {
      lyrics = await readEmbedded(song.path);
      lyrics ??= Lyrics.parse(await _platform.sidecarLyrics(song));
    } on Object {
      // A file that went away has no lyrics to show.
    }
    if (!identical(_song, song) || lyrics == null) return;
    _lyrics = lyrics;
    notifyListeners();
  }

  static Future<Lyrics?> readEmbedded(String path) => Isolate.run(() {
    final tags = readTags(path);
    final found = [
      for (final key in const ['SYNCEDLYRICS', 'LYRICS', 'UNSYNCEDLYRICS'])
        for (final text in tags.all(key)) ?Lyrics.parse(text),
    ];
    return found.where((l) => l.timed).firstOrNull ?? found.firstOrNull;
  });

  @override
  void dispose() {
    _player.removeListener(_update);
    super.dispose();
  }
}

class LyricsView extends StatelessWidget {
  const LyricsView({
    super.key,
    required this.song,
    required this.lyrics,
    required this.player,
    this.fontSize = 25,
  });

  final Song song;
  final Lyrics lyrics;
  final PlayerController player;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final locale = songLocale(song);
    final faded = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0x00000000),
          Color(0xFF000000),
          Color(0xFF000000),
          Color(0x00000000),
        ],
        stops: [0, 0.12, 0.82, 1],
      ).createShader(rect),
      child: lyrics.timed
          ? _TimedLyrics(
              key: ObjectKey(lyrics),
              lyrics: lyrics,
              player: player,
              locale: locale,
              fontSize: fontSize,
            )
          : ListView.builder(
              key: ObjectKey(lyrics),
              padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 6),
              itemCount: lyrics.lines.length,
              itemBuilder: (context, i) => Text(
                lyrics.lines[i].text,
                locale: locale,
                style: TextStyle(
                  fontSize: fontSize * 0.72,
                  height: 1.7,
                  fontWeight: FontWeight.w500,
                  color: onPlayer.withValues(alpha: 0.88),
                ),
              ),
            ),
    );
    return RepaintBoundary(child: faded);
  }
}

/// One line's motion. Each has its own spring, so the lines follow one
/// another instead of moving as a block.
class _Line {
  double y = 0;
  double vy = 0;
  double scale = _rest;
  double vscale = 0;
  double light = 0;
  double height = 0;

  static const _rest = 0.94;
}

class _TimedLyrics extends StatefulWidget {
  const _TimedLyrics({
    super.key,
    required this.lyrics,
    required this.player,
    required this.locale,
    required this.fontSize,
  });

  final Lyrics lyrics;
  final PlayerController player;
  final Locale? locale;
  final double fontSize;

  @override
  State<_TimedLyrics> createState() => _TimedLyricsState();
}

class _TimedLyricsState extends State<_TimedLyrics>
    with SingleTickerProviderStateMixin {
  /// Moves slightly ahead, so a line arrives as it is sung.
  static const _lead = Duration(milliseconds: 180);
  static const _anchor = 0.3;

  late final Ticker _ticker = createTicker(_tick);
  late final List<_Line> _lines = [
    for (final _ in widget.lyrics.lines) _Line(),
  ];
  final _repaint = ValueNotifier(0);
  final _active = ValueNotifier(-1);
  final _following = ValueNotifier(true);
  Duration _last = Duration.zero;
  Size _viewport = Size.zero;
  bool _placed = false;
  bool _calm = false;
  double _scroll = 0;
  double _fling = 0;
  Timer? _wake;
  StreamSubscription<Duration>? _jumps;

  PlayerController get _player => widget.player;

  @override
  void initState() {
    super.initState();
    _active.value = widget.lyrics.lineAt(_player.position + _lead);
    _player.addListener(_start);
    _jumps = _player.jumps.listen((_) => _start());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = reducedMotion(context);
    // Coming back into view, time has passed without any ticks.
    if (TickerMode.valuesOf(context).enabled) _start();
  }

  void _start() {
    _wake?.cancel();
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  /// The top of line [i] with the first line at zero.
  double _topOf(int i) {
    var y = 0.0;
    for (var k = 0; k < i; k++) {
      y += _lines[k].height;
    }
    return y;
  }

  /// Takes the laid out line heights, and places everything at once the first
  /// time or after a resize.
  void _measure(Size viewport, List<Size> sizes) {
    var same = viewport == _viewport && _placed;
    for (final (i, size) in sizes.indexed) {
      if (_lines[i].height != size.height) {
        _lines[i].height = size.height;
        same = false;
      }
    }
    if (same) return;
    _viewport = viewport;
    _placed = true;
    var y = _following.value
        ? viewport.height * _anchor - _topOf(math.max(0, _active.value))
        : _scroll;
    for (final (i, line) in _lines.indexed) {
      final on = i == _active.value;
      line
        ..y = y
        ..vy = 0
        ..scale = on ? 1 : _Line._rest
        ..vscale = 0
        ..light = _lightFor(i);
      y += line.height;
    }
  }

  double _lightFor(int i) {
    if (i == _active.value) return 1;
    if (!_following.value) return 0.62;
    return (0.5 - (i - _active.value).abs() * 0.035).clamp(0.2, 0.5);
  }

  void _tick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.032);
    _last = elapsed;
    if (!_placed) return;
    _active.value = widget.lyrics.lineAt(_player.position + _lead);
    var moving = false;

    if (!_following.value && _fling != 0) {
      _scroll += _fling * dt;
      _fling *= math.exp(-dt * 3.2);
      if (_fling.abs() < 8) {
        _fling = 0;
        _followIfNear();
      }
      _clampScroll();
      moving = true;
    }

    var target = _following.value
        ? _viewport.height * _anchor - _topOf(math.max(0, _active.value))
        : _scroll;
    for (final (i, line) in _lines.indexed) {
      final distance = (i - math.max(0, _active.value)).abs();
      final far = (target - line.y).abs() > _viewport.height * 2;
      if (_calm || far) {
        line
          ..y = target
          ..vy = 0;
      } else {
        final k = _following.value
            ? ui.lerpDouble(190, 70, (distance / 9).clamp(0, 1))!
            : 900.0;
        final (y, vy) = _step(line.y, line.vy, target, k, 0.92, dt);
        line
          ..y = y
          ..vy = vy;
        moving |= (target - y).abs() > 0.05 || vy.abs() > 1;
      }
      final size = i == _active.value ? 1.0 : _Line._rest;
      final (scale, vscale) = _calm
          ? (1.0, 0.0)
          : _step(line.scale, line.vscale, size, 200, 0.85, dt);
      line
        ..scale = scale
        ..vscale = vscale;
      final light = _lightFor(i);
      line.light += (light - line.light) * (1 - math.exp(-dt * 11));
      if ((light - line.light).abs() > 0.004) {
        moving = true;
      } else {
        line.light = light;
      }
      target += line.height;
    }
    _repaint.value++;
    if (!moving) _sleep();
  }

  /// Stops drawing until the next line is due.
  void _sleep() {
    _ticker.stop();
    _wake?.cancel();
    if (!_player.playing) return;
    final next = _active.value + 1;
    if (next >= _lines.length) return;
    final wait = widget.lyrics.lines[next].time! - _lead - _player.position;
    _wake = Timer(wait.isNegative ? Duration.zero : wait, _start);
  }

  static (double, double) _step(
    double x,
    double v,
    double to,
    double k,
    double ratio,
    double dt,
  ) {
    final c = 2 * ratio * math.sqrt(k);
    final h = dt / 4;
    for (var i = 0; i < 4; i++) {
      v += (k * (to - x) - c * v) * h;
      x += v * h;
    }
    return (x, v);
  }

  // --- Scrolling by hand ---------------------------------------------------

  void _grab() {
    _fling = 0;
    if (_following.value) {
      final at = math.max(0, _active.value);
      _scroll = _lines[at].y - _topOf(at);
      _following.value = false;
    }
    _start();
  }

  void _dragBy(double dy) {
    final before = _scroll;
    _scroll += dy;
    _clampScroll();
    // Straight to the finger; only what was still settling keeps its spring.
    for (final line in _lines) {
      line.y += _scroll - before;
    }
    _start();
  }

  void _clampScroll() {
    final top = _viewport.height * 0.5;
    final bottom = top - _topOf(_lines.length);
    final to = _scroll.clamp(math.min<double>(bottom, top), top);
    if (to != _scroll) {
      _scroll = to;
      _fling = 0;
    }
  }

  void _followIfNear() {
    final at = math.max(0, _active.value);
    final y = _scroll + _topOf(at);
    if ((y - _viewport.height * _anchor).abs() < 48) _follow();
  }

  void _follow() {
    _fling = 0;
    _following.value = true;
    _start();
  }

  void _seekTo(int i) {
    _player.seek(widget.lyrics.lines[i].time!);
    if (!_player.playing) _player.play();
    _follow();
  }

  @override
  void dispose() {
    _wake?.cancel();
    _jumps?.cancel();
    _player.removeListener(_start);
    _ticker.dispose();
    _repaint.dispose();
    _active.dispose();
    _following.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent) return;
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {
          _grab();
          _fling = 0;
          _scroll -= event.scrollDelta.dy;
          _clampScroll();
          _start();
        });
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => _grab(),
        onVerticalDragUpdate: (d) => _dragBy(d.delta.dy),
        onVerticalDragEnd: (d) {
          _fling = d.velocity.pixelsPerSecond.dy;
          if (_fling.abs() < 8) _followIfNear();
          _start();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Flow(
              delegate: _LyricsDelegate(this),
              children: [
                for (final (i, line) in widget.lyrics.lines.indexed)
                  _LineText(
                    index: i,
                    line: line,
                    active: _active,
                    following: _following,
                    locale: widget.locale,
                    fontSize: widget.fontSize,
                    onTap: () => _seekTo(i),
                  ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 44,
              child: Center(
                child: ValueListenableBuilder(
                  valueListenable: _following,
                  builder: (context, following, child) => IgnorePointer(
                    ignoring: following,
                    child: AnimatedScale(
                      scale: following ? 0.8 : 1,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutBack,
                      child: AnimatedOpacity(
                        opacity: following ? 0 : 1,
                        duration: const Duration(milliseconds: 160),
                        child: child,
                      ),
                    ),
                  ),
                  child: FilledButton.icon(
                    onPressed: _follow,
                    icon: const Icon(Icons.my_location_rounded, size: 18),
                    label: const Text('Current line'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LyricsDelegate extends FlowDelegate {
  _LyricsDelegate(this.state) : super(repaint: state._repaint);

  final _TimedLyricsState state;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth);

  @override
  void paintChildren(FlowPaintingContext context) {
    state._measure(context.size, [
      for (var i = 0; i < context.childCount; i++) context.getChildSize(i)!,
    ]);
    for (var i = 0; i < context.childCount; i++) {
      final line = state._lines[i];
      if (line.y > context.size.height || line.y + line.height < 0) continue;
      final middle = line.height / 2;
      context.paintChild(
        i,
        opacity: line.light.clamp(0, 1),
        transform: Matrix4.translationValues(0, line.y + middle, 0)
          ..scaleByDouble(line.scale, line.scale, 1, 1)
          ..translateByDouble(0, -middle, 0, 1),
      );
    }
  }

  @override
  bool shouldRepaint(_LyricsDelegate oldDelegate) => oldDelegate.state != state;
}

class _LineText extends StatefulWidget {
  const _LineText({
    required this.index,
    required this.line,
    required this.active,
    required this.following,
    required this.locale,
    required this.fontSize,
    required this.onTap,
  });

  final int index;
  final LyricLine line;
  final ValueNotifier<int> active;
  final ValueNotifier<bool> following;
  final Locale? locale;
  final double fontSize;
  final VoidCallback onTap;

  @override
  State<_LineText> createState() => _LineTextState();
}

class _LineTextState extends State<_LineText> {
  late double _blur = _wanted();
  bool _hover = false;

  double _wanted() {
    if (!widget.following.value || widget.active.value < 0) return 0;
    final distance = (widget.index - widget.active.value).abs();
    return distance < 2 ? 0 : math.min(distance * 0.5, 2.5);
  }

  void _update() {
    final blur = _wanted();
    if (blur != _blur) setState(() => _blur = blur);
  }

  @override
  void initState() {
    super.initState();
    widget.active.addListener(_update);
    widget.following.addListener(_update);
  }

  @override
  void dispose() {
    widget.active.removeListener(_update);
    widget.following.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final empty = widget.line.text.isEmpty;
    final text = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      child: Text(
        widget.line.text,
        locale: widget.locale,
        style: TextStyle(
          fontSize: empty ? widget.fontSize * 0.5 : widget.fontSize,
          height: 1.32,
          fontWeight: FontWeight.w700,
          color: onPlayer,
        ),
      ),
    );
    if (empty) return text;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: onPlayer.withValues(alpha: _hover ? 0.12 : 0),
            borderRadius: BorderRadius.circular(14),
          ),
          child: TweenAnimationBuilder(
            tween: Tween<double>(end: _hover ? 0 : _blur),
            duration: const Duration(milliseconds: 320),
            builder: (context, blur, child) => ImageFiltered(
              enabled: blur > 0.05,
              imageFilter: ui.ImageFilter.blur(
                sigmaX: blur,
                sigmaY: blur,
                tileMode: TileMode.decal,
              ),
              child: child,
            ),
            child: text,
          ),
        ),
      ),
    );
  }
}
