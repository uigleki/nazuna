import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../library/lyrics.dart';
import '../library/song.dart';
import '../library/tags.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import 'l10n.dart';
import 'accent.dart';
import 'theme.dart';
import 'tokens.dart';

/// Loads the lyrics of whatever is playing.
class LyricsController extends ChangeNotifier {
  LyricsController(this._player, this._platform, this._settings)
    : _tree = _settings.lyricsTree {
    _player.addListener(_update);
    _settings.addListener(_onSettings);
    _update();
  }

  final PlayerController _player;
  final AppPlatform _platform;
  final Settings _settings;
  String? _tree;
  Song? _song;
  Lyrics? _lyrics;
  bool _read = false;
  int _loads = 0;

  /// The song [lyrics] belongs to.
  Song? get song => _song;
  Lyrics? get lyrics => _lyrics;

  /// Whether the song is known to have no lyrics, rather than still being read.
  bool get missing => _read && _lyrics == null;

  void _update() {
    final song = _player.song;
    if (song?.version == _song?.version) return;
    _song = song;
    _lyrics = null;
    _read = false;
    notifyListeners();
    if (song != null) unawaited(_load(song));
  }

  void _onSettings() {
    if (_tree == _settings.lyricsTree) return;
    _tree = _settings.lyricsTree;
    _song = null;
    _update();
  }

  Future<void> _load(Song song) async {
    final load = ++_loads;
    Lyrics? lyrics;
    try {
      lyrics = await readEmbedded(song.path);
      lyrics ??= Lyrics.parse(await _platform.sidecarLyrics(song));
    } on Object {
      // A file that went away has no lyrics to show
    }
    if (load != _loads || !identical(_song, song)) return;
    _lyrics = lyrics;
    _read = true;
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
    _settings.removeListener(_onSettings);
    super.dispose();
  }
}

class LyricsView extends StatelessWidget {
  const LyricsView({
    super.key,
    required this.song,
    required this.lyrics,
    required this.player,
    required this.style,
    required this.plainStyle,
  });

  final Song song;
  final Lyrics lyrics;
  final PlayerController player;

  /// The type of timed lyrics, which are sung along to.
  final TextStyle style;

  /// The type of lyrics without times, which are read.
  final TextStyle plainStyle;

  @override
  Widget build(BuildContext context) {
    final locale = songLocale(song);
    return RepaintBoundary(
      child: lyrics.timed
          ? _TimedLyrics(
              key: ObjectKey(lyrics),
              lyrics: lyrics,
              player: player,
              locale: locale,
              style: style,
            )
          : ShaderMask(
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
              child: ListView.builder(
                key: ObjectKey(lyrics),
                padding: const EdgeInsets.symmetric(
                  vertical: Space.xxxl,
                  horizontal: _LinePadding.horizontal,
                ),
                itemCount: lyrics.lines.length,
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.only(bottom: Space.s),
                  child: Text(
                    lyrics.lines[i].text,
                    locale: locale,
                    style: plainStyle.copyWith(color: context.onPlayer),
                  ),
                ),
              ),
            ),
    );
  }
}

/// How a line looks at rest.
/// Each look is a picture, drawn once: blurring and fading live text takes several offscreen buffers for every line and frame.
enum _Look {
  active(1, 0),
  clear(_rest, 0),
  soft1(_rest, 1),
  soft2(_rest, 1.5),
  soft3(_rest, 2),
  soft4(_rest, 2.5);

  const _Look(this.scale, this.blur);

  final double scale;
  final double blur;

  static const _rest = 0.94;

  static _Look at(int distance) =>
      distance < 5 ? values[math.max(distance, 1)] : soft4;
}

/// A stretch of a line sung in one go: from [x] to [toX], within one row of the wrapped text.
typedef _Stretch = ({
  double start,
  double end,
  double x,
  double toX,
  double left,
  double right,
  double top,
  double bottom,
});

/// Where the words of a line are, to color them as they are sung.
class _Sweep {
  _Sweep(this._stretches, this.bottom);

  /// Null for a line whose words have no times.
  static _Sweep? of(LyricLine line, TextPainter text) {
    if (line.marks.isEmpty) return null;
    final rows = text.computeLineMetrics();
    final bottoms = <double>[];
    for (final row in rows) {
      bottoms.add((bottoms.lastOrNull ?? 0) + row.height);
    }
    int rowOf(TextBox box) {
      final row = bottoms.indexWhere((b) => (box.top + box.bottom) / 2 < b);
      return row < 0 ? rows.length - 1 : row;
    }

    final found = <(double, double, int, TextBox)>[];
    for (final (i, to) in line.marks.indexed.skip(1)) {
      final from = line.marks[i - 1];
      final boxes = text.getBoxesForSelection(
        TextSelection(baseOffset: from.at, extentOffset: to.at),
      );
      final width = boxes.fold(0.0, (sum, box) => sum + box.right - box.left);
      if (width == 0) continue;
      var at = _msOf(from.time);
      final rate = (_msOf(to.time) - at) / width;
      for (final box in boxes) {
        final end = at + (box.right - box.left) * rate;
        found.add((at, end, rowOf(box), box));
        at = end;
      }
    }
    if (found.isEmpty) return null;
    return _Sweep([
      for (final (start, end, row, box) in found)
        (
          start: start,
          end: end,
          x: box.start,
          toX: box.end,
          left: found.firstWhere((f) => f.$3 == row).$4.start,
          right: found.lastWhere((f) => f.$3 == row).$4.end,
          top: row == 0 ? double.negativeInfinity : bottoms[row - 1],
          bottom: bottoms[row],
        ),
    ], bottoms[found.last.$3]);
  }

  final List<_Stretch> _stretches;

  /// Where the translation starts, if there is one.
  final double bottom;

  static double _msOf(Duration time) =>
      time.inMicroseconds / Duration.microsecondsPerMillisecond;

  bool endsAfter(Duration position) => _stretches.last.end > _msOf(position);

  /// The row being sung at [position], sung up to `from` and not from `to` on, with [soft] between them.
  ({double top, double bottom, double from, double to}) at(
    Duration position,
    double soft,
  ) {
    final now = _msOf(position);
    var i = _stretches.length - 1;
    while (i > 0 && _stretches[i].start > now) {
      i--;
    }
    final s = _stretches[i];
    final length = s.end - s.start;
    final done = length > 0
        ? ((now - s.start) / length).clamp(0.0, 1.0)
        : (now < s.start ? 0.0 : 1.0);
    final edge = s.x + (s.toX - s.x) * done;
    // Starts before the row and ends after it, so its ends are not left half colored
    final width = s.right - s.left;
    final through = width == 0 ? 1.0 : (edge - s.left) / width;
    final reach = width < 0 ? -soft : soft;
    final to = edge + reach * through;
    return (top: s.top, bottom: s.bottom, from: to - reach, to: to);
  }
}

/// One line's motion and pictures.
/// Each has its own spring, so the lines follow one another instead of moving as a block.
class _Line {
  _Line(this.text, this.sweep);

  /// Room for the blur to spread.
  static const _bleed = 8.0;

  final TextPainter text;
  final _Sweep? sweep;
  final _pictures = <_Look, ui.Image>{};

  double y = 0;
  double vy = 0;
  double scale = _Look._rest;
  double vscale = 0;
  double light = 0;
  double hover = 0;
  bool hovered = false;

  _Look from = _Look.clear;
  _Look to = _Look.clear;
  double mix = 1;

  bool get empty => text.plainText.isEmpty;
  double get height => text.height + 2 * _LinePadding.vertical;

  ui.Image picture(_Look look, double pixelRatio) =>
      _pictures[look] ??= _draw(look, pixelRatio);

  bool has(_Look look) => empty || _pictures.containsKey(look);

  ui.Image _draw(_Look look, double pixelRatio) {
    final scale = look.scale * pixelRatio;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    if (look.blur > 0) {
      canvas.saveLayer(
        null,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: look.blur,
            sigmaY: look.blur,
            tileMode: TileMode.decal,
          ),
      );
    }
    text.paint(canvas, const Offset(_bleed, _bleed));
    if (look.blur > 0) canvas.restore();
    final recording = recorder.endRecording();
    final image = recording.toImageSync(
      ((text.width + 2 * _bleed) * scale).ceil(),
      ((text.height + 2 * _bleed) * scale).ceil(),
    );
    recording.dispose();
    return image;
  }

  void forget() {
    for (final picture in _pictures.values) {
      picture.dispose();
    }
    _pictures.clear();
  }

  void dispose() {
    forget();
    text.dispose();
  }
}

abstract final class _LinePadding {
  static const horizontal = Space.s;
  static const vertical = Space.s;

  /// Room on the right for the time of a line.
  static const time = Space.xxxl;
}

class _TimedLyrics extends StatefulWidget {
  const _TimedLyrics({
    super.key,
    required this.lyrics,
    required this.player,
    required this.locale,
    required this.style,
  });

  final Lyrics lyrics;
  final PlayerController player;
  final Locale? locale;
  final TextStyle style;

  @override
  State<_TimedLyrics> createState() => _TimedLyricsState();
}

class _TimedLyricsState extends State<_TimedLyrics>
    with SingleTickerProviderStateMixin {
  /// Moves slightly ahead, so a line arrives as it is sung.
  static const _lead = Duration(milliseconds: 180);
  static const _anchor = 0.3;

  late final Ticker _ticker = createTicker(_tick);
  List<_Line> _lines = const [];
  ui.FragmentShader? _shader;
  double _pixelRatio = 1;
  double _textWidth = 0;

  /// How far the color of the words being sung fades out.
  double _softEdge = 0;
  Duration _position = Duration.zero;
  Color _ink = const Color(0x00000000);
  final _repaint = ValueNotifier(0);
  int _active = -1;
  final _following = ValueNotifier(true);
  Duration _last = Duration.zero;
  Size _viewport = Size.zero;
  Object? _laidOut;
  bool _calm = false;
  double _scroll = 0;
  double _fling = 0;

  /// How much the times of the lines show, which they do while scrolled by hand.
  double _times = 0;
  Timer? _wake;
  StreamSubscription<Duration>? _jumps;

  PlayerController get _player => widget.player;

  @override
  void initState() {
    super.initState();
    _position = _player.position;
    _active = widget.lyrics.lineAt(_position + _lead);
    _player.addListener(_start);
    _jumps = _player.jumps.listen((_) => _start());
    ui.FragmentProgram.fromAsset('shaders/lyric.frag').then((program) {
      if (!mounted) return;
      _shader = program.fragmentShader();
      _repaint.value++;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.disableAnimationsOf(context);
    // Coming back into view, time has passed without any ticks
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

  _Line _lineOf(LyricLine line, TextStyle style, TextScaler scaler) {
    final text = TextPainter(
      text: TextSpan(
        text: line.text,
        locale: widget.locale,
        style: line.text.isEmpty
            ? style.copyWith(fontSize: style.fontSize! / 2)
            : style,
      ),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: widget.locale,
    )..layout(maxWidth: math.max(0, _textWidth));
    return _Line(text, _Sweep.of(line, text));
  }

  /// Lays the lines out for [viewport] and places them all at once, unless nothing changed.
  void _layOut(Size viewport) {
    // Bold, as lyrics sung along to are in other players
    final style = DefaultTextStyle.of(context).style.merge(
      widget.style.copyWith(
        fontWeight: FontWeight.w700,
        color: context.onPlayer,
      ),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final key = (viewport.width, style, scaler, pixelRatio);
    if (key != _laidOut) {
      _laidOut = key;
      _pixelRatio = pixelRatio;
      _softEdge = scaler.scale(style.fontSize!) * 0.4;
      _textWidth =
          viewport.width - 2 * _LinePadding.horizontal - _LinePadding.time;
      for (final line in _lines) {
        line.dispose();
      }
      _lines = [
        for (final line in widget.lyrics.lines) _lineOf(line, style, scaler),
      ];
    } else if (viewport == _viewport) {
      return;
    }
    _viewport = viewport;
    var y = _following.value
        ? viewport.height * _anchor - _topOf(math.max(0, _active))
        : _scroll;
    for (final (i, line) in _lines.indexed) {
      final look = _lookFor(i);
      line
        ..y = y
        ..vy = 0
        ..scale = look.scale
        ..vscale = 0
        ..light = _lightFor(i)
        ..from = look
        ..to = look
        ..mix = 1;
      y += line.height;
    }
  }

  _Look _lookFor(int i) {
    if (i == _active) return _Look.active;
    if (!_following.value || _active < 0 || _lines[i].hovered) {
      return _Look.clear;
    }
    return _Look.at((i - _active).abs());
  }

  static const _restLight = 0.62;

  /// The light of words not sung yet, which is that of the next line.
  double get _unsungLight => ui.lerpDouble(0.465, _restLight, _times)!;

  double _lightFor(int i) {
    if (i == _active) return 1;
    if (!_following.value) return _restLight;
    return (0.5 - (i - _active).abs() * 0.035).clamp(0.2, 0.5);
  }

  void _tick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.032);
    _last = elapsed;
    if (_lines.isEmpty) return;
    _position = _player.position;
    _active = widget.lyrics.lineAt(_position + _lead);
    var moving =
        _player.playing &&
        _active >= 0 &&
        (_lines[_active].sweep?.endsAfter(_position) ?? false);
    // Spread out, as a new line changes the look of every other one.
    var drawings = 2;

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
        ? _viewport.height * _anchor - _topOf(math.max(0, _active))
        : _scroll;
    final times = _following.value ? 0.0 : 1.0;
    _times += (times - _times) * (1 - math.exp(-dt * 11));
    if ((times - _times).abs() > 0.004) {
      moving = true;
    } else {
      _times = times;
    }
    for (final (i, line) in _lines.indexed) {
      final distance = (i - math.max(0, _active)).abs();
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
      final size = i == _active ? 1.0 : _Look._rest;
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
      final hover = line.hovered ? 1.0 : 0.0;
      line.hover += (hover - line.hover) * (1 - math.exp(-dt * 20));
      if ((hover - line.hover).abs() > 0.01) {
        moving = true;
      } else {
        line.hover = hover;
      }
      if (line.y > _viewport.height || line.y + line.height < 0) {
        line
          ..forget()
          ..from = _lookFor(i)
          ..to = line.from
          ..mix = 1;
      } else {
        final look = _lookFor(i);
        if (look != line.to) {
          line
            ..from = line.mix < 0.5 ? line.from : line.to
            ..to = look
            ..mix = 0;
        }
        if (line.mix < 1) {
          moving = true;
          if (!line.has(line.to) && drawings > 0) {
            drawings--;
            line.picture(line.to, _pixelRatio);
          }
          if (line.has(line.to)) line.mix = math.min(1, line.mix + dt / 0.28);
        }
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
    final next = _active + 1;
    if (next >= _lines.length) return;
    final wait = widget.lyrics.lines[next].time! - _lead - _player.position;
    _wake = Timer(
      wait.isNegative ? Duration.zero : wait * (1 / _player.speed),
      _start,
    );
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
      final at = math.max(0, _active);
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
    final at = math.max(0, _active);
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
    for (final line in _lines) {
      line.dispose();
    }
    _shader?.dispose();
    _following.dispose();
    super.dispose();
  }

  /// What a line is to the pointer and to a screen reader.
  Widget _target(int i, _Line line) {
    void hover(bool value) {
      line.hovered = value;
      _start();
    }

    return Semantics(
      label: line.text.plainText,
      onTap: () => _seekTo(i),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => hover(true),
        onExit: (_) => hover(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => _seekTo(i),
          child: ExcludeSemantics(
            child: Container(
              alignment: AlignmentDirectional.centerEnd,
              padding: const EdgeInsets.symmetric(
                horizontal: _LinePadding.horizontal,
              ),
              child: Text(
                formatDuration(widget.lyrics.lines[i].time!),
                style: context.text.labelMedium!.copyWith(
                  color: context.onPlayer.withValues(alpha: 0.7),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _ink = context.onPlayer;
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
            LayoutBuilder(
              builder: (context, box) {
                _layOut(box.biggest);
                return CustomPaint(
                  painter: _LyricsPainter(this),
                  child: Flow(
                    delegate: _LyricsDelegate(this),
                    children: [
                      for (final (i, line) in _lines.indexed)
                        SizedBox(
                          height: line.height,
                          child: line.empty ? null : _target(i, line),
                        ),
                    ],
                  ),
                );
              },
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
                      duration: Durations.short4,
                      curve: Curves.easeOutBack,
                      child: AnimatedOpacity(
                        opacity: following ? 0 : 1,
                        duration: Durations.short3,
                        child: child,
                      ),
                    ),
                  ),
                  child: Accent(
                    child: FilledButton.icon(
                      onPressed: _follow,
                      icon: const Icon(Icons.my_location_rounded, size: 18),
                      label: Text(context.l10n.currentLine),
                    ),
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

/// Keeps the times, and what the pointer touches, where the lines are drawn.
class _LyricsDelegate extends FlowDelegate {
  _LyricsDelegate(this.state) : super(repaint: state._repaint);

  final _TimedLyricsState state;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth);

  @override
  void paintChildren(FlowPaintingContext context) {
    for (final (i, line) in state._lines.indexed) {
      if (line.y > context.size.height || line.y + line.height < 0) continue;
      final y = (line.y + line.height / 2) / context.size.height;
      context.paintChild(
        i,
        transform: Matrix4.translationValues(0, line.y, 0),
        // Fades at the edges as the shader does
        opacity: state._times * math.min(y / 0.12, (1 - y) / 0.18).clamp(0, 1),
      );
    }
  }

  @override
  bool shouldRepaint(_LyricsDelegate oldDelegate) => oldDelegate.state != state;
}

class _LyricsPainter extends CustomPainter {
  _LyricsPainter(this.state) : super(repaint: state._repaint);

  final _TimedLyricsState state;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = state._shader;
    if (shader == null) return;
    final pixelRatio = state._pixelRatio;
    for (final line in state._lines) {
      if (line.empty) continue;
      if (line.y > size.height || line.y + line.height < 0) continue;
      final light = line.light.clamp(0.0, 1.0);
      final middle = line.y + line.height / 2;
      if (line.hover > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              0,
              middle - line.height / 2 * line.scale,
              size.width,
              line.height * line.scale,
            ),
            Radius.circular(Corner.medium * line.scale),
          ),
          Paint()
            ..color = state._ink.withValues(alpha: 0.12 * line.hover * light),
        );
      }

      final from = line.picture(line.from, pixelRatio);
      final to = line.mix > 0 ? line.picture(line.to, pixelRatio) : from;
      double snap(double at) => (at * pixelRatio).roundToDouble() / pixelRatio;
      final still = line.vy.abs() < 1 && line.mix == 1;
      var origin = Offset(
        (_LinePadding.horizontal - _Line._bleed) * line.scale,
        middle -
            (line.height / 2 - _LinePadding.vertical + _Line._bleed) *
                line.scale,
      );
      // Between pixels, resting text would be blurred by its own sampling.
      if (still) origin = Offset(snap(origin.dx), snap(origin.dy));
      Size sizeOf(ui.Image image, _Look look) =>
          Size(image.width.toDouble(), image.height.toDouble()) *
          (line.scale / look.scale / pixelRatio);
      final fromSize = sizeOf(from, line.from);
      final toSize = sizeOf(to, line.mix > 0 ? line.to : line.from);
      shader
        ..setFloat(0, origin.dx)
        ..setFloat(1, origin.dy)
        ..setFloat(2, fromSize.width)
        ..setFloat(3, fromSize.height)
        ..setFloat(4, toSize.width)
        ..setFloat(5, toSize.height)
        ..setFloat(6, line.mix)
        ..setFloat(7, light)
        ..setFloat(8, size.height);
      _setSweep(shader, line, origin, light);
      shader
        ..setImageSampler(0, from, filterQuality: FilterQuality.low)
        ..setImageSampler(1, to, filterQuality: FilterQuality.low);
      _fillRect(canvas, origin & toSize, shader);
    }
  }

  void _setSweep(
    ui.FragmentShader shader,
    _Line line,
    Offset origin,
    double light,
  ) {
    final sweep = line.sweep;
    if (sweep == null) {
      shader.setFloat(9, light);
      return;
    }
    final row = sweep.at(state._position, state._softEdge);
    double x(double at) => origin.dx + (at + _Line._bleed) * line.scale;
    double y(double at) => origin.dy + (at + _Line._bleed) * line.scale;
    shader
      ..setFloat(9, math.min(light, state._unsungLight))
      ..setFloat(10, x(row.from))
      ..setFloat(11, x(row.to))
      ..setFloat(12, row.top.isFinite ? y(row.top) : -1e6)
      ..setFloat(13, y(row.bottom))
      ..setFloat(14, y(sweep.bottom));
  }

  @override
  bool shouldRepaint(_LyricsPainter oldDelegate) => true;
}

/// Impeller draws a rectangle with a shader through three offscreen passes, but vertices directly.
void _fillRect(Canvas canvas, Rect rect, ui.FragmentShader shader) {
  final corners = ui.Vertices(VertexMode.triangleStrip, [
    rect.topLeft,
    rect.topRight,
    rect.bottomLeft,
    rect.bottomRight,
  ]);
  canvas.drawVertices(corners, BlendMode.srcOver, Paint()..shader = shader);
  corners.dispose();
}
