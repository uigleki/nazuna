import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../library/lyrics.dart';
import '../../playback/player.dart';
import 'lyrics_line.dart';

/// Moves the lines of timed lyrics with the song, or by hand.
class LyricsMotion extends ChangeNotifier {
  LyricsMotion(
    TickerProvider vsync, {
    required this.lyrics,
    required this.player,
    required this.locale,
  }) {
    _ticker = vsync.createTicker(_tick);
    position = player.position;
    _active = lyrics.lineAt(position + _lead);
    player.addListener(start);
    _jumps = player.jumps.listen((_) => _onJump());
    unawaited(_loadShader());
  }

  final Lyrics lyrics;
  final PlayerController player;
  final Locale? locale;
  bool _disposed = false;

  Future<void> _loadShader() async {
    final program = await ui.FragmentProgram.fromAsset('shaders/lyric.frag');
    if (_disposed) return;
    shader = program.fragmentShader();
    notifyListeners();
  }

  /// Moves slightly ahead, so a line arrives as it is sung.
  static const _lead = Duration(milliseconds: 180);
  static const _anchor = 0.3;

  /// How far lines glide after a jump at most, in screens. Those further from the
  /// current one follow more slowly, and would run into each other on a longer way.
  static const _reach = 1.0;

  /// Where lines come in after a longer way, in screens from their place.
  static const _entry = 0.7;

  /// How fast they leave and come in, in screens per second.
  static const _leapSpeed = 3.5;
  static const _fadeOut = 0.12;
  static const _fadeIn = 0.18;

  late final Ticker _ticker;
  List<LineMotion> lines = const [];

  /// The lines laid out so far are those from [_first] up to [_end].
  /// A whole song takes longer than a frame, so the ones out of view follow a few at a time.
  int _first = 0;
  int _end = 0;
  late void Function(int i) _layOutLine;
  ui.FragmentShader? shader;
  double pixelRatio = 1;
  double _textWidth = 0;

  /// How far the color of the words being sung fades out.
  double softEdge = 0;
  Duration position = Duration.zero;
  int _active = -1;
  final following = ValueNotifier(true);
  Duration _last = Duration.zero;
  Size _viewport = Size.zero;
  Object? _laidOut;
  bool calm = false;
  double _scroll = 0;
  double _fling = 0;

  /// Where the finger would have the lines, which resist past their ends, or null while none holds them.
  double? _hand;

  /// Whether the last press stopped lines that were gliding by for all to see.
  bool caught = false;

  /// How much the lines show, which fade out and in to skip most of a long way.
  double presence = 1;

  /// Which way the lines are leaving, or zero.
  double _leaving = 0;

  /// Runs while jumps follow each other, as when a key is held.
  Timer? _jumping;

  /// How much the times of the lines show, which they do while scrolled by hand.
  double times = 0;
  Timer? _wake;
  StreamSubscription<Duration>? _jumps;

  void start() {
    _wake?.cancel();
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  /// The top of line [i] with the first line at zero.
  double _topOf(int i) {
    var y = 0.0;
    for (var k = 0; k < i; k++) {
      y += lines[k].height;
    }
    return y;
  }

  (TextPainter, Sweep?) _textOf(
    LyricLine line,
    TextStyle style,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final text = TextPainter(
      text: TextSpan(
        text: line.text,
        locale: locale,
        style: line.text.isEmpty
            ? style.copyWith(fontSize: style.fontSize! / 2)
            : style,
      ),
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
    )..layout(maxWidth: math.max(0, _textWidth));
    return (text, Sweep.of(line, text));
  }

  bool get _laidOutAll => _first == 0 && _end == lines.length;
  bool _isLaidOut(int i) => i >= _first && i < _end;

  void _layOutAbove() {
    final below = lines[_first];
    _layOutLine(--_first);
    final line = lines[_first];
    line
      ..y = below.y - line.height
      ..vy = below.vy;
  }

  void _layOutBelow() {
    final above = lines[_end - 1];
    _layOutLine(_end);
    lines[_end++]
      ..y = above.y + above.height
      ..vy = above.vy;
  }

  /// Lays out the lines in view while they follow the song.
  void _layOutInView() {
    final at = math.max(0, _active);
    final above = _viewport.height * _anchor;
    while (_end < lines.length &&
        _topOf(_end) - _topOf(at) < _viewport.height - above) {
      _layOutBelow();
    }
    while (_first > 0 && _topOf(at) < above) {
      _layOutAbove();
    }
  }

  void _layOutRest() {
    while (_end < lines.length) {
      _layOutBelow();
    }
    while (_first > 0) {
      _layOutAbove();
    }
  }

  /// Lays the lines in view out for [viewport] and places them all at once, unless nothing changed.
  void layOut(
    Size viewport, {
    required TextStyle style,
    required TextScaler scaler,
    required TextDirection direction,
    required double pixelRatio,
  }) {
    final key = (viewport.width, style, scaler, direction, pixelRatio);
    if (key != _laidOut) {
      _laidOut = key;
      this.pixelRatio = pixelRatio;
      softEdge = scaler.scale(style.fontSize!) * 0.4;
      _textWidth =
          viewport.width - 2 * LinePadding.horizontal - LinePadding.time;
      for (final line in lines) {
        line.dispose();
      }
      lines = [for (final _ in lyrics.lines) LineMotion()];
      _layOutLine = (i) {
        final (text, sweep) = _textOf(
          lyrics.lines[i],
          style,
          scaler,
          direction,
        );
        lines[i].layOut(text, sweep);
      };
      _first = math.max(0, _active);
      _layOutLine(_first);
      _end = _first + 1;
    } else if (viewport == _viewport) {
      return;
    }
    _viewport = viewport;
    following.value ? _layOutInView() : _layOutRest();
    if (!_laidOutAll) start();
    _scroll = _within(_scroll);
    _leaving = 0;
    var y = following.value
        ? viewport.height * _anchor - _topOf(math.max(0, _active))
        : _scroll;
    for (final (i, line) in lines.indexed) {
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

  LineLook _lookFor(int i) {
    if (i == _active) return LineLook.active;
    if (!following.value || _active < 0 || lines[i].hovered) {
      return LineLook.clear;
    }
    return LineLook.at((i - _active).abs());
  }

  static const _restLight = 0.62;

  /// The light of words not sung yet, which is that of the next line.
  double get unsungLight => ui.lerpDouble(0.465, _restLight, times)!;

  double _lightFor(int i) {
    if (i == _active) return 1;
    if (!following.value) return _restLight;
    return (0.5 - (i - _active).abs() * 0.035).clamp(0.2, 0.5);
  }

  void _tick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.032);
    _last = elapsed;
    if (lines.isEmpty) return;
    position = player.position;
    _active = lyrics.lineAt(position + _lead);
    var moving =
        player.playing &&
        _active >= 0 &&
        (lines[_active].sweep?.endsAfter(position) ?? false);
    // Spread out, as a new line changes the look of every other one.
    var drawings = 2;
    if (!_laidOutAll) {
      moving = true;
      if (!_isLaidOut(math.max(0, _active))) {
        _layOutRest();
      } else {
        _layOutInView();
        for (var i = 0; i < 2; i++) {
          if (_end < lines.length) _layOutBelow();
          if (_first > 0) _layOutAbove();
        }
      }
    }

    final end = _within(_scroll);
    if (!following.value && _hand == null && end != _scroll) {
      final (scroll, speed) = _step(_scroll, _fling, end, 200, 1, dt);
      final settled = (scroll - end).abs() < 0.5 && speed.abs() < 8;
      final furthest = _viewport.height / 2;
      _scroll = settled ? end : scroll.clamp(end - furthest, end + furthest);
      _fling = settled ? 0 : speed;
      if (settled) _followIfNear();
      moving = true;
    } else if (!following.value && _fling != 0) {
      _scroll += _fling * dt;
      _fling *= math.exp(-dt * 3.2);
      if (_fling.abs() < 8) {
        _fling = 0;
        _followIfNear();
      }
      moving = true;
    }

    var target = following.value
        ? _viewport.height * _anchor - _topOf(math.max(0, _active))
        : _scroll;
    final shown = following.value ? 0.0 : 1.0;
    times += (shown - times) * (1 - math.exp(-dt * 11));
    if ((shown - times).abs() > 0.004) {
      moving = true;
    } else {
      times = shown;
    }
    moving |= _leap(target, dt);
    for (final (i, line) in lines.indexed) {
      final distance = (i - math.max(0, _active)).abs();
      final far = (target - line.y).abs() > _viewport.height * 2;
      if (calm || far && _leaving == 0) {
        line
          ..y = target
          ..vy = 0;
      } else if (_leaving == 0) {
        final k = following.value
            ? ui.lerpDouble(190, 70, (distance / 9).clamp(0, 1))!
            : 900.0;
        final (y, vy) = _step(line.y, line.vy, target, k, 0.92, dt);
        line
          ..y = y
          ..vy = vy;
        moving |= (target - y).abs() > 0.05 || vy.abs() > 1;
      }
      final size = i == _active ? 1.0 : LineLook.rest;
      final (scale, vscale) = calm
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
            line.picture(line.to, pixelRatio);
          }
          if (line.has(line.to)) line.mix = math.min(1, line.mix + dt / 0.28);
        }
      }
      target += line.height;
    }
    notifyListeners();
    if (!moving) _sleep();
  }

  void _onJump() {
    // Fading for each of them would keep the lines hidden
    if (!(_jumping?.isActive ?? false)) _leaveIfFar();
    _jumping?.cancel();
    _jumping = Timer(const Duration(milliseconds: 500), () {});
    start();
  }

  /// Starts to fade the lines over the way to the current one, if it is long.
  void _leaveIfFar() {
    if (calm || !following.value || _ticker.muted || lines.isEmpty) return;
    final at = math.max(0, lyrics.lineAt(player.position + _lead));
    if (!_isLaidOut(at)) _layOutRest();
    final way = _viewport.height * _anchor - lines[at].y;
    if (way.abs() > _viewport.height * _reach) _leaving = way.sign;
  }

  /// Takes the lines most of a long way to [top] unseen, and returns whether it is at it.
  bool _leap(double top, double dt) {
    if (calm) {
      _leaving = 0;
      presence = 1;
      return false;
    }
    if (_leaving == 0) {
      presence = math.min(1, presence + dt / _fadeIn);
      return presence < 1;
    }
    presence = math.max(0, presence - dt / _fadeOut);
    final speed = _leaving * _leapSpeed * _viewport.height * (1 - presence);
    var y = top - _leaving * _entry * _viewport.height;
    for (final line in lines) {
      line
        ..y = presence > 0 ? line.y + speed * dt : y
        ..vy = speed;
      y += line.height;
    }
    if (presence == 0) _leaving = 0;
    return true;
  }

  /// Stops drawing until the next line is due.
  void _sleep() {
    _ticker.stop();
    _wake?.cancel();
    if (!player.playing) return;
    final next = _active + 1;
    if (next >= lines.length) return;
    final wait = lyrics.lines[next].time! - _lead - player.position;
    _wake = Timer(
      wait.isNegative ? Duration.zero : wait * (1 / player.speed),
      start,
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

  /// Stops lines that glide, as when touched.
  void touch() {
    final gliding = !following.value && _fling != 0;
    if (gliding) _hand = _reached(_scroll);
    caught = gliding && _fling.abs() > 50;
    _fling = 0;
  }

  /// Ends a press that never dragged the lines.
  void release() {
    if (_hand != null) letGo(0);
  }

  void grab() {
    _layOutRest();
    _fling = 0;
    _leaving = 0;
    if (following.value) {
      final at = math.max(0, _active);
      _scroll = lines[at].y - _topOf(at);
      following.value = false;
    }
    _hand ??= _reached(_scroll);
    start();
  }

  void dragBy(double dy) {
    final before = _scroll;
    final hand = _hand = (_hand ?? _reached(_scroll)) + dy;
    final end = _within(hand);
    _scroll = end + _stretch(hand - end);
    // Straight to the finger; only what was still settling keeps its spring.
    for (final line in lines) {
      line.y += _scroll - before;
    }
    start();
  }

  /// The nearest place to [scroll] that has lines to show.
  double _within(double scroll) {
    final top = _viewport.height * 0.5;
    // The last line may be further up while it is followed than its place at the end
    final bottom = math.min(
      top - _topOf(lines.length),
      _viewport.height * _anchor - _topOf(math.max(0, lines.length - 1)),
    );
    return scroll.clamp(math.min<double>(bottom, top), top);
  }

  /// How far lines pulled past their end by [pull] give way, ever less and at most a screen, as lists on iOS do.
  double _stretch(double pull) {
    final screen = _viewport.height;
    return screen == 0
        ? 0
        : pull * 0.55 * screen / (screen + pull.abs() * 0.55);
  }

  /// Where a finger would be that holds the lines at [scroll], the inverse of [_stretch].
  double _reached(double scroll) {
    final end = _within(scroll);
    final over = scroll - end;
    return over == 0
        ? scroll
        : end + over / (0.55 * (1 - over.abs() / _viewport.height));
  }

  void _followIfNear() {
    final at = math.max(0, _active);
    final y = _scroll + _topOf(at);
    if ((y - _viewport.height * _anchor).abs() < 48) follow();
  }

  void follow() {
    _hand = null;
    _fling = 0;
    following.value = true;
    _leaveIfFar();
    start();
  }

  /// Lets the lines go at [velocity], or follow the song again when near.
  void letGo(double velocity) {
    _hand = null;
    _fling = velocity;
    if (_fling.abs() < 8) _followIfNear();
    start();
  }

  /// Scrolls by a step of the wheel.
  void scrollBy(double dy) {
    grab();
    _hand = null;
    _scroll = _within(_scroll + dy);
    start();
  }

  void hover(LineMotion line, bool hovered) {
    line.hovered = hovered;
    start();
  }

  void seekTo(int i) {
    player.seek(lyrics.lines[i].time!);
    if (!player.playing) player.play();
    follow();
  }

  @override
  void dispose() {
    _disposed = true;
    _wake?.cancel();
    _jumping?.cancel();
    unawaited(_jumps?.cancel());
    player.removeListener(start);
    _ticker.dispose();
    for (final line in lines) {
      line.dispose();
    }
    shader?.dispose();
    following.dispose();
    super.dispose();
  }
}
