import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode, Springs;

import '../library/song.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import '../playback/queue.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'frozen.dart';
import 'l10n.dart';
import 'lyrics_view.dart';
import 'motion.dart';
import 'queue_view.dart';
import 'sheet_layout.dart';
import 'sleep_sheet.dart';
import 'song_actions.dart';
import 'theme.dart';
import 'tokens.dart';
import 'seek_bar.dart';

enum PlayerPanel { none, lyrics, queue }

/// Opens, closes, and turns the player, from wherever it is asked.
class SheetController extends ChangeNotifier {
  SheetController(TickerProvider vsync)
    : open = SpringValue(vsync, spring: Springs.sheet);

  final SpringValue open;

  /// Set from the system's setting.
  bool calm = false;
  PlayerPanel? _panel;

  /// What the user asked for. Null until then, so each layout can have its
  /// own default.
  PlayerPanel? get panel => _panel;
  set panel(PlayerPanel? value) {
    _panel = value;
    notifyListeners();
  }

  bool get isOpen => open.target > 0.5;

  void expand({double? velocity}) => _go(1, velocity);
  void collapse({double? velocity}) => _go(0, velocity);

  void _go(double to, double? velocity) {
    final was = isOpen;
    calm ? open.fadeTo(to) : open.to(to, velocity: velocity);
    if (was != isOpen) notifyListeners();
  }

  /// Follows Android's back gesture, which runs from 0 to 1.
  void peekBack(double progress) =>
      open.value = 1 - 0.42 * Curves.easeOut.transform(progress);

  @override
  void dispose() {
    open.dispose();
    super.dispose();
  }
}

/// The mini player and the full player as one surface.
class PlayerSheet extends StatefulWidget {
  const PlayerSheet({super.key, required this.controller});

  final SheetController controller;

  @override
  State<PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends State<PlayerSheet>
    with TickerProviderStateMixin {
  late final App _app = context.app;
  late final LyricsController _lyrics = _app.lyrics;
  late final _panel = SpringValue(this, spring: Springs.sheet);
  late final _swipe = SpringValue(this, spring: Springs.swipe, tolerance: 0.3);
  late final _pulse = SpringValue(this, value: 1, spring: Springs.bouncy);
  late final _mix = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 700),
  );
  late final Ticker _drift = createTicker(_onDrift);
  final _time = ValueNotifier(0.0);
  Duration _lastDrift = Duration.zero;

  _Backdrop? _backdrop;
  bool _light = false;
  Color _empty = const Color(0x00000000);
  Color _shadow = const Color(0x00000000);
  Artwork? _from;
  Artwork? _to;
  PlayerPanel _shown = PlayerPanel.none;

  /// Counts panels opened from closed, which start over rather than fade
  /// from what was last shown.
  int _openings = 0;

  SheetController get _sheet => widget.controller;
  PlayerController get _player => _app.player;

  @override
  void initState() {
    super.initState();
    _Backdrop.load().then((backdrop) {
      if (!mounted) return backdrop.dispose();
      setState(() => _backdrop = backdrop);
    });
    _to = _app.artwork.current;
    _app.artwork.addListener(_onArtwork);
    _player.addListener(_onPlayer);
    _lyrics.addListener(_syncPanel);
    _sheet.addListener(_syncPanel);
    _sheet.open.addListener(_syncDrift);
    _app.settings.addListener(_syncAwake);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depends on the size, which decides the default panel.
    _syncPanel();
    _syncDrift();
  }

  SheetMode get _mode => sheetModeFor(MediaQuery.sizeOf(context));

  PlayerPanel get _wantedPanel {
    final panel =
        _sheet.panel ??
        (_mode == SheetMode.desktop ? PlayerPanel.lyrics : PlayerPanel.none);
    // Without lyrics the cover takes the room, so nothing looks missing.
    return panel == PlayerPanel.lyrics && _lyrics.lyrics == null
        ? PlayerPanel.none
        : panel;
  }

  void _syncPanel() {
    if (!mounted) return;
    _syncAwake();
    final wanted = _wantedPanel;
    setState(() {
      // The old panel stays while it fades out.
      if (wanted != PlayerPanel.none) {
        if (wanted != _shown && _panel.value < 0.01) _openings++;
        _shown = wanted;
      }
    });
    final to = wanted == PlayerPanel.none ? 0.0 : 1.0;
    if (_panel.target == to) return;
    if (_sheet.open.value < 0.01) {
      _panel.jump(to);
    } else if (_sheet.calm) {
      _panel.fadeTo(to);
    } else {
      _panel.to(to);
    }
  }

  void _toggle(PlayerPanel panel) =>
      _sheet.panel = _wantedPanel == panel ? PlayerPanel.none : panel;

  bool _awake = false;

  void _syncAwake() {
    final platform = _app.platform;
    if (platform is! AndroidPlatform) return;
    final awake =
        _app.settings.keepScreenOn &&
        _player.playing &&
        _sheet.isOpen &&
        _wantedPanel == PlayerPanel.lyrics;
    if (awake == _awake) return;
    _awake = awake;
    platform.keepScreenOn(awake);
  }

  void _onPlayer() {
    _syncAwake();
    final rest = _player.playing ? 1.0 : 0.92;
    if (_pulse.target != rest) {
      _sheet.calm ? _pulse.jump(1) : _pulse.to(rest);
    }
    _syncDrift();
  }

  void _onArtwork() {
    final next = _app.artwork.current;
    if (identical(next, _to)) return setState(() {});
    setState(() {
      _from = _to;
      _to = next;
    });
    _mix.forward(from: 0);
  }

  /// The background drifts only while music plays in view.
  void _syncDrift() {
    final run = _player.playing && !_sheet.calm && _sheet.open.value > 0.01;
    if (run == _drift.isActive) return;
    if (run) {
      _lastDrift = Duration.zero;
      _drift.start();
    } else {
      _drift.stop();
    }
  }

  void _onDrift(Duration elapsed) {
    _time.value += (elapsed - _lastDrift).inMicroseconds / 1e6;
    _lastDrift = elapsed;
  }

  // --- Gestures ------------------------------------------------------------

  double _dragFrom = 0;
  double _dragged = 0;
  bool _dragging = false;

  double get _travel => _layout().travel;

  void _onDown(DragDownDetails _) {
    if (_sheet.open.isMoving) _sheet.open.hold();
  }

  void _onStart(DragStartDetails _) {
    _dragging = true;
    _dragged = 0;
    _dragFrom = _sheet.open.value;
  }

  void _onUpdate(DragUpdateDetails d) {
    _dragged += d.delta.dy;
    _sheet.open.value = rubber(_dragFrom - _dragged / _travel);
  }

  void _onEnd(DragEndDetails d) {
    _dragging = false;
    final speed = -d.velocity.pixelsPerSecond.dy / _travel;
    // Where the surface would glide to on its own decides the side.
    _sheet.open.value + speed * 0.18 > 0.5
        ? _sheet.expand(velocity: speed)
        : _sheet.collapse(velocity: speed);
  }

  /// A press that held the moving sheet but never dragged it lets it go on.
  void _onCancel() {
    if (_dragging || _sheet.open.value == _sheet.open.target) return;
    _sheet.isOpen ? _sheet.expand() : _sheet.collapse();
  }

  /// The distance between neighboring covers while swiping.
  double _pitch(SheetLayout l) =>
      l.open < 0.5 ? l.sheet.width : l.cover.width + 28;

  void _onSwipe(DragUpdateDetails d) {
    final at = _swipe.value + d.delta.dx;
    final blocked = at > 0
        ? _player.queue.preceding == null
        : _player.queue.following == null;
    _swipe.value = blocked ? _swipe.value + d.delta.dx * 0.25 : at;
  }

  void _onSwipeEnd(DragEndDetails d) {
    final speed = d.velocity.pixelsPerSecond.dx;
    final pitch = _pitch(_layout());
    final glide = _swipe.value + speed * 0.15;
    final enough = math.min(110, pitch * 0.4);
    if (glide.abs() > enough && glide.sign == _swipe.value.sign) {
      final forward = glide < 0;
      final target = forward
          ? _player.queue.following
          : _player.queue.preceding;
      if (target != null) {
        forward ? _player.next() : _player.back();
        // The neighbor becomes the current cover without moving.
        _swipe.value += forward ? pitch : -pitch;
      }
    }
    _sheet.calm ? _swipe.jump(0) : _swipe.to(0, velocity: speed);
  }

  // --- Building ------------------------------------------------------------

  SheetLayout _layout() {
    final media = MediaQuery.of(context);
    final open = _sheet.open.value;
    return SheetLayout(
      size: media.size,
      top: media.viewPadding.top,
      bottom: media.viewPadding.bottom,
      // With reduced motion the open player fades over the mini one instead.
      open: _sheet.calm ? (open > 0.5 ? 1 : 0) : open,
      panel: _sheet.calm ? (_panel.value > 0.5 ? 1 : 0) : _panel.value,
    );
  }

  @override
  void dispose() {
    _app.artwork.removeListener(_onArtwork);
    _player.removeListener(_onPlayer);
    _lyrics.removeListener(_syncPanel);
    _sheet.removeListener(_syncPanel);
    _sheet.open.removeListener(_syncDrift);
    _app.settings.removeListener(_syncAwake);
    if (_awake) (_app.platform as AndroidPlatform).keepScreenOn(false);
    _panel.dispose();
    _swipe.dispose();
    _pulse.dispose();
    _mix.dispose();
    _drift.dispose();
    _time.dispose();
    _backdrop?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    final theme = playerTheme(
      _app.artwork.current?.seed,
      Theme.of(context).brightness,
    );
    _light = theme.brightness == Brightness.light;
    _empty = theme.colorScheme.surfaceContainerHighest;
    _shadow = theme.colorScheme.shadow;
    final mini = RepaintBoundary(
      child: mode == SheetMode.desktop
          ? _DesktopMini(
              player: _player,
              textStart: _layout().miniText,
              onQueue: () => _openPanel(PlayerPanel.queue),
              onLyrics: () => _openPanel(PlayerPanel.lyrics),
            )
          : _PhoneMini(player: _player, textStart: _layout().miniText),
    );
    final title = RepaintBoundary(
      child: _FullTitle(player: _player, centered: false),
    );
    final controls = RepaintBoundary(
      child: _FullControls(
        player: _player,
        lyrics: _lyrics,
        panel: _wantedPanel,
        desktop: mode == SheetMode.desktop,
        onPanel: _toggle,
      ),
    );
    final panel = _buildPanel();
    final top = IconButton(
      tooltip: context.l10n.closePlayer,
      onPressed: _sheet.collapse,
      icon: const Icon(Icons.keyboard_arrow_down_rounded),
      color: context.onPlayerDim,
    );

    return Theme(
      data: theme,
      child: IconTheme(
        data: IconThemeData(color: context.onPlayer),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: context.onPlayer),
          child: AnimatedBuilder(
            animation: Listenable.merge([_sheet.open, _panel]),
            builder: (context, _) {
              final l = _layout();
              final sheet = l.sheet;
              final fade = l.fullOpacity;
              Widget place(
                Rect rect,
                double opacity,
                Widget child, {
                double dy = 0,
              }) => Positioned.fromRect(
                rect: rect,
                child: Transform.translate(
                  offset: Offset(0, dy),
                  child: _Faded(opacity: opacity, child: child),
                ),
              );
              final stack = Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(painter: _SheetPainter(this, l)),
                    ),
                  ),
                  place(
                    Rect.fromLTWH(0, 0, l.miniWidth, l.mini),
                    l.miniOpacity,
                    mini,
                  ),
                  if (_shown != PlayerPanel.none)
                    place(
                      l.panelArea,
                      fade * l.panel.clamp(0, 1),
                      panel,
                      dy: l.rise + (1 - l.panel) * Space.xl,
                    ),
                  place(l.controls, fade, controls, dy: l.rise),
                  place(l.title, fade, title, dy: l.rise),
                  Positioned(
                    left: mode == SheetMode.desktop ? Space.s : 0,
                    right: mode == SheetMode.desktop ? null : 0,
                    top: l.top + Space.s,
                    child: _Faded(
                      opacity: mode == SheetMode.desktop
                          ? fade
                          : fade * (1 - l.panel).clamp(0, 1),
                      child: Center(child: top),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: l.cover,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (!_sheet.isOpen) return _sheet.expand();
                        if (mode != SheetMode.desktop && _panel.target == 1) {
                          _sheet.panel = PlayerPanel.none;
                        }
                      },
                      onHorizontalDragUpdate: _onSwipe,
                      onHorizontalDragEnd: _onSwipeEnd,
                      child: Semantics(
                        image: true,
                        label: context.l10n.cover,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
              );
              return Stack(
                children: [
                  Positioned.fromRect(
                    rect: sheet,
                    child: GestureDetector(
                      onTap: _sheet.isOpen ? null : _sheet.expand,
                      onVerticalDragDown: _onDown,
                      onVerticalDragStart: _onStart,
                      onVerticalDragUpdate: _onUpdate,
                      onVerticalDragEnd: _onEnd,
                      onVerticalDragCancel: _onCancel,
                      onHorizontalDragUpdate: l.open < 0.5 ? _onSwipe : null,
                      onHorizontalDragEnd: l.open < 0.5 ? _onSwipeEnd : null,
                      child: _sheet.calm && _sheet.open.isMoving
                          ? Opacity(
                              opacity: (2 * _sheet.open.value - 1).abs().clamp(
                                0,
                                1,
                              ),
                              child: stack,
                            )
                          : stack,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Lines of lyrics, as large as the space for them allows.
  TextStyle _lyricsStyle(BuildContext context) => switch (_mode) {
    SheetMode.desktop => context.text.headlineMedium!,
    SheetMode.phone => context.text.headlineSmall!,
    SheetMode.landscape => context.text.titleLarge!,
  };

  TextStyle _scaled(TextStyle style) =>
      style.copyWith(fontSize: style.fontSize! * _app.settings.lyricsScale);

  void _openPanel(PlayerPanel panel) {
    _sheet.panel = panel;
    _sheet.expand();
  }

  Widget _buildPanel() {
    final lyrics = _lyrics.lyrics;
    final song = _lyrics.song;
    final child = _shown == PlayerPanel.queue
        ? QueueView(key: const ValueKey('queue'), player: _player)
        : lyrics == null || song == null
        ? const SizedBox.expand(key: ValueKey('none'))
        : ListenableBuilder(
            key: ObjectKey(lyrics),
            listenable: _app.settings,
            builder: (context, _) => LyricsView(
              song: song,
              lyrics: lyrics,
              player: _player,
              style: _scaled(_lyricsStyle(context)),
              plainStyle: _scaled(
                _mode == SheetMode.landscape
                    ? context.text.titleMedium!
                    : context.text.titleLarge!,
              ),
            ),
          );
    return AnimatedSwitcher(
      key: ValueKey(_openings),
      duration: const Duration(milliseconds: 260),
      child: child,
    );
  }
}

/// Fades a child, and takes it out of hit testing, animation, and the
/// accessibility tree while it can't be seen.
class _Faded extends StatelessWidget {
  const _Faded({required this.opacity, required this.child});

  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final seen = opacity > 0.5;
    return TickerMode(
      enabled: opacity > 0,
      child: ExcludeFocus(
        excluding: !seen,
        child: ExcludeSemantics(
          excluding: !seen,
          child: IgnorePointer(
            ignoring: !seen,
            child: Frozen(
              frozen: opacity > 0 && opacity < 1,
              opacity: opacity,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The drifting colors behind the player. They are so soft that a tiny picture
/// holds all of them, and filling the window from it takes a fraction of the
/// time.
class _Backdrop {
  _Backdrop._(this._colors, this._fill);

  static Future<_Backdrop> load() async {
    final [colors, fill] = await Future.wait([
      ui.FragmentProgram.fromAsset('shaders/backdrop.frag'),
      ui.FragmentProgram.fromAsset('shaders/backdrop_fill.frag'),
    ]);
    return _Backdrop._(colors.fragmentShader(), fill.fragmentShader());
  }

  static const _pixels = 160;

  final ui.FragmentShader _colors;
  final ui.FragmentShader _fill;
  ui.Image? _picture;

  ui.FragmentShader draw({
    required Size size,
    required double time,
    required ui.Image from,
    required ui.Image to,
    required double mix,
    required bool light,
  }) {
    const area = Rect.fromLTWH(0, 0, _pixels * 1.0, _pixels * 1.0);
    _colors
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, area.width)
      ..setFloat(3, area.height)
      ..setFloat(4, time)
      ..setFloat(5, mix)
      ..setFloat(6, light ? 1 : 0)
      ..setImageSampler(0, from, filterQuality: FilterQuality.medium)
      ..setImageSampler(1, to, filterQuality: FilterQuality.medium);
    final recorder = ui.PictureRecorder();
    Canvas(recorder, area).drawPaint(Paint()..shader = _colors);
    final recording = recorder.endRecording();
    _picture?.dispose();
    final picture = _picture = recording.toImageSync(_pixels, _pixels);
    recording.dispose();
    return _fill
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setImageSampler(0, picture, filterQuality: FilterQuality.low);
  }

  void dispose() {
    _picture?.dispose();
    _colors.dispose();
    _fill.dispose();
  }
}

/// Draws the background and the covers, which change on every frame, without
/// building or laying out widgets.
class _SheetPainter extends CustomPainter {
  _SheetPainter(this.state, this.l)
    : super(
        repaint: Listenable.merge([
          state._swipe,
          state._pulse,
          state._mix,
          state._time,
        ]),
      );

  final _PlayerSheetState state;
  final SheetLayout l;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(l.radius));
    if (l.open < 1) {
      // Material 3's level 3, as other floating bars are.
      canvas.drawShadow(Path()..addRRect(shape), state._shadow, 6, false);
    }
    _paintBackdrop(canvas, shape);
    if (state._swipe.value == 0) {
      _paintCovers(canvas);
    } else {
      canvas
        ..save()
        ..clipRRect(shape);
      _paintCovers(canvas);
      canvas.restore();
    }
  }

  void _paintBackdrop(Canvas canvas, RRect shape) {
    final to = state._to;
    final backdrop = state._backdrop;
    final paint = Paint();
    if (to == null || backdrop == null) {
      paint.color = state._empty;
    } else {
      paint.shader = backdrop.draw(
        size: shape.outerRect.size,
        // Starts away from zero, where the picture would be undistorted.
        time: state._time.value + 20,
        from: (state._from ?? to).blurred,
        to: to.blurred,
        mix: Curves.easeInOut.transform(state._mix.value),
        light: state._light,
      );
    }
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawPaint(paint)
      ..restore();
  }

  void _paintCovers(Canvas canvas) {
    final slot = l.cover;
    final swipe = state._swipe.value;
    final open = l.open.clamp(0.0, 1.0);
    final quiet = l.mode == SheetMode.desktop ? open : open * (1 - l.panel);
    final pulse = 1 + (state._pulse.value - 1) * quiet;
    final artwork = state._app.artwork;
    final queue = state._player.queue;

    void draw(Song? song, Artwork? art, double dx, double scale) {
      if (art == null && song == null) return;
      final box = Rect.fromCenter(
        center: slot.center + Offset(dx, 0),
        width: slot.width * scale,
        height: slot.height * scale,
      );
      final radius = Radius.circular(l.coverRadius * scale);
      final shape = RRect.fromRectAndRadius(box, radius);
      if (open > 0.1) {
        canvas.drawRRect(
          shape.shift(Offset(0, 10 * open)),
          Paint()
            ..color = Colors.black.withValues(alpha: 0.32 * open)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 20 * open),
        );
      }
      canvas
        ..save()
        ..clipRRect(shape);
      if (art != null) {
        ArtworkController.paintCover(canvas, box, art.image);
      } else {
        final (a, b) = placeholderColors(song!);
        canvas.drawRect(
          box,
          Paint()
            ..shader = ui.Gradient.linear(box.topLeft, box.bottomRight, [a, b]),
        );
      }
      canvas.restore();
    }

    final pitch = state._pitch(l);
    if (swipe > 0.5) {
      final song = queue.preceding?.song;
      draw(song, artwork.of(song), swipe - pitch, 1);
    } else if (swipe < -0.5) {
      final song = queue.following?.song;
      draw(song, artwork.of(song), swipe + pitch, 1);
    }
    final song = queue.current?.song;
    draw(song, artwork.of(song) ?? artwork.current, swipe, pulse);
  }

  @override
  bool shouldRepaint(_SheetPainter oldDelegate) => true;
}

// --- Controls --------------------------------------------------------------

/// The play button, Material 3 Expressive's filled toggle icon button: round
/// while paused, square while playing.
class PlayButton extends StatefulWidget {
  const PlayButton({super.key, required this.player, required this.size});

  final PlayerController player;
  final ButtonSizeVariant size;

  @override
  State<PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<PlayButton>
    with SingleTickerProviderStateMixin {
  late final _shape = SpringValue(
    this,
    value: widget.player.playing ? 1 : 0,
    spring: Springs.bouncy,
  );

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_update);
  }

  void _update() {
    final to = widget.player.playing ? 1.0 : 0.0;
    if (to == _shape.target) return;
    reducedMotion(context) ? _shape.jump(to) : _shape.to(to);
    setState(() {});
  }

  @override
  void dispose() {
    widget.player.removeListener(_update);
    _shape.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final playing = widget.player.playing;
    final button = ExpressiveButton.of(widget.size);
    final icon = AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween(begin: 0.6, end: 1.0).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: Icon(
        playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        key: ValueKey(playing),
        size: button.icon,
        color: colors.onPrimary,
      ),
    );
    return Tooltip(
      message: playing ? context.l10n.pause : context.l10n.play,
      child: AnimatedBuilder(
        animation: _shape,
        child: SizedBox.square(
          dimension: button.side,
          child: Center(child: icon),
        ),
        builder: (context, child) {
          final shape = RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              math.max(
                0,
                ui.lerpDouble(button.side / 2, button.square, _shape.value)!,
              ),
            ),
          );
          return Material(
            color: colors.primary,
            shape: shape,
            child: InkWell(
              customBorder: shape,
              onTap: widget.player.toggle,
              child: child,
            ),
          );
        },
      ),
    );
  }
}

class _PlayerIcon extends StatelessWidget {
  const _PlayerIcon(
    this.icon, {
    required this.label,
    required this.onPressed,
    this.size = ButtonSizeVariant.small,
    this.width = IconButtonWidthVariant.standard,
    this.on,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final ButtonSizeVariant size;
  final IconButtonWidthVariant width;

  /// Whether a toggle is on. Null for plain buttons.
  final bool? on;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    isSelected: on,
    color: on == false ? context.onPlayerDim : context.onPlayer,
    style: IconButton.styleFrom(
      sizeVariant: size,
      iconButtonWidth: width,
      foregroundColor: on == false ? context.onPlayerDim : context.onPlayer,
      disabledForegroundColor: context.onPlayer.withValues(alpha: 0.38),
      backgroundColor: on ?? false
          ? context.onPlayer.withValues(alpha: 0.16)
          : null,
    ),
    icon: Icon(icon),
  );
}

/// Shuffle, previous, play, next and repeat: a large play button between
/// narrow large skip buttons, or all a size smaller where there is no room.
List<Widget> _transport(
  PlayerController player,
  AppLocalizations l10n, {
  required ButtonSizeVariant play,
  required ButtonSizeVariant skip,
  required ButtonSizeVariant toggle,
  IconButtonWidthVariant toggleWidth = IconButtonWidthVariant.standard,
}) {
  final queue = player.queue;
  return [
    _PlayerIcon(
      Icons.shuffle_rounded,
      label: queue.shuffle ? l10n.shuffleOn : l10n.shuffleOff,
      size: toggle,
      width: toggleWidth,
      on: queue.shuffle,
      onPressed: () => player.shuffle = !queue.shuffle,
    ),
    _PlayerIcon(
      Icons.skip_previous_rounded,
      label: l10n.previous,
      size: skip,
      width: IconButtonWidthVariant.narrow,
      onPressed: player.song == null ? null : player.previous,
    ),
    PlayButton(player: player, size: play),
    _PlayerIcon(
      Icons.skip_next_rounded,
      label: l10n.next,
      size: skip,
      width: IconButtonWidthVariant.narrow,
      onPressed: queue.following == null ? null : player.next,
    ),
    _PlayerIcon(
      queue.repeat == RepeatMode.one
          ? Icons.repeat_one_rounded
          : Icons.repeat_rounded,
      label: switch (queue.repeat) {
        RepeatMode.off => l10n.repeatOff,
        RepeatMode.all => l10n.repeatAll,
        RepeatMode.one => l10n.repeatOne,
      },
      size: toggle,
      width: toggleWidth,
      on: queue.repeat != RepeatMode.off,
      onPressed: player.cycleRepeat,
    ),
  ];
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.song});

  final Song? song;

  @override
  Widget build(BuildContext context) {
    final collections = context.app.collections;
    return ListenableBuilder(
      listenable: collections,
      builder: (context, _) {
        final song = this.song;
        final on = song != null && collections.isFavorite(song);
        return IconButton(
          tooltip: on
              ? context.l10n.removeFromFavorites
              : context.l10n.addToFavorites,
          onPressed: song == null
              ? null
              : () => collections.toggleFavorite(song),
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutBack,
            transitionBuilder: (child, animation) =>
                ScaleTransition(scale: animation, child: child),
            child: Icon(
              on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              key: ValueKey(on),
              color: on ? Theme.of(context).colorScheme.primary : null,
            ),
          ),
        );
      },
    );
  }
}

class _PhoneMini extends StatelessWidget {
  const _PhoneMini({required this.player, required this.textStart});

  final PlayerController player;

  /// Where the text starts, after the cover the sheet draws.
  final double textStart;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final song = player.song;
      return Padding(
        padding: EdgeInsetsDirectional.only(start: textStart, end: Space.xs),
        child: Row(
          children: [
            Expanded(
              child: song == null
                  ? Text(context.l10n.nothingPlaying)
                  : SongText(song, artistStyle: _dim(context)),
            ),
            _PlayerIcon(
              player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              label: player.playing ? context.l10n.pause : context.l10n.play,
              onPressed: player.toggle,
            ),
            _PlayerIcon(
              Icons.skip_next_rounded,
              label: context.l10n.next,
              onPressed: player.queue.following == null ? null : player.next,
            ),
          ],
        ),
      );
    },
  );
}

TextStyle _dim(BuildContext context) => TextStyle(color: context.onPlayerDim);

class _DesktopMini extends StatelessWidget {
  const _DesktopMini({
    required this.player,
    required this.textStart,
    required this.onQueue,
    required this.onLyrics,
  });

  final PlayerController player;

  /// Where the text starts, after the cover the sheet draws.
  final double textStart;
  final VoidCallback onQueue;
  final VoidCallback onLyrics;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final song = player.song;
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: textStart,
          end: Space.s,
          top: Space.s,
          bottom: Space.s,
        ),
        // Spotify's player bar: the controls in the middle two fifths.
        child: Row(
          spacing: Space.l,
          children: [
            Expanded(
              flex: 3,
              child: Row(
                children: [
                  Flexible(
                    child: song == null
                        ? Text(context.l10n.nothingPlaying)
                        : SongText(song, artistStyle: _dim(context)),
                  ),
                  if (song != null) FavoriteButton(song: song),
                ],
              ),
            ),
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: _transport(
                        player,
                        context.l10n,
                        play: ButtonSizeVariant.small,
                        skip: ButtonSizeVariant.small,
                        toggle: ButtonSizeVariant.small,
                      ),
                    ),
                  ),
                  Expanded(child: SeekBar(player: player, inlineTimes: true)),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              child: LayoutBuilder(
                builder: (context, box) => Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _PlayerIcon(
                      Icons.lyrics_outlined,
                      label: context.l10n.lyrics,
                      onPressed: onLyrics,
                    ),
                    _PlayerIcon(
                      Icons.queue_music_rounded,
                      label: context.l10n.queue,
                      onPressed: onQueue,
                    ),
                    if (box.maxWidth >= _volumeWidth + 3 * Sizes.target)
                      VolumeControl(player: player),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

const _volumeWidth = 160.0;

class VolumeControl extends StatelessWidget {
  const VolumeControl({super.key, required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final volume = player.volume;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PlayerIcon(
            volume == 0
                ? Icons.volume_off_rounded
                : volume < 0.5
                ? Icons.volume_down_rounded
                : Icons.volume_up_rounded,
            label: volume == 0 ? context.l10n.unmute : context.l10n.mute,
            onPressed: player.toggleMute,
          ),
          SizedBox(
            width: _volumeWidth,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: context.onPlayer,
                inactiveTrackColor: context.onPlayer.withValues(alpha: 0.24),
                thumbColor: context.onPlayer,
              ),
              child: Slider(
                value: volume,
                onChanged: player.setVolume,
                semanticFormatterCallback: (v) =>
                    context.l10n.volumePercent((v * 100).round()),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _FullTitle extends StatelessWidget {
  const _FullTitle({required this.player, required this.centered});

  final PlayerController player;
  final bool centered;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final song = player.song;
      if (song == null) return const SizedBox.shrink();
      return Row(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, ?current],
                ),
                child: SongText(
                  song,
                  key: ValueKey(song.signature),
                  // Material 3 Expressive's emphasized title.
                  titleStyle: context.text.titleLarge!.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  artistStyle: context.text.bodyLarge!.copyWith(
                    color: context.onPlayerDim,
                  ),
                ),
              ),
            ),
          ),
          FavoriteButton(song: song),
          SongMenuButton(song: song, color: context.onPlayer),
        ],
      );
    },
  );
}

class _FullControls extends StatelessWidget {
  const _FullControls({
    required this.player,
    required this.lyrics,
    required this.panel,
    required this.desktop,
    required this.onPanel,
  });

  final PlayerController player;
  final LyricsController lyrics;
  final PlayerPanel panel;
  final bool desktop;
  final ValueChanged<PlayerPanel> onPanel;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final asleep = player.sleepAt != null || player.stopsAfterCurrent;
      return Column(
        spacing: Space.s,
        children: [
          SeekBar(player: player),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final large = box.maxWidth >= PlayerButtons.snugRow;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: _transport(
                    player,
                    context.l10n,
                    play: large
                        ? ButtonSizeVariant.large
                        : ButtonSizeVariant.medium,
                    skip: large
                        ? ButtonSizeVariant.large
                        : ButtonSizeVariant.medium,
                    toggle: ButtonSizeVariant.medium,
                    toggleWidth: box.maxWidth >= PlayerButtons.row
                        ? IconButtonWidthVariant.standard
                        : IconButtonWidthVariant.narrow,
                  ),
                );
              },
            ),
          ),
          SizedBox(
            height: Sizes.target,
            child: Row(
              mainAxisAlignment: desktop
                  ? MainAxisAlignment.spaceBetween
                  : MainAxisAlignment.spaceEvenly,
              children: [
                _PlayerIcon(
                  Icons.lyrics_outlined,
                  label: lyrics.lyrics == null
                      ? context.l10n.noLyrics
                      : context.l10n.lyrics,
                  on: panel == PlayerPanel.lyrics,
                  onPressed: lyrics.lyrics == null
                      ? null
                      : () => onPanel(PlayerPanel.lyrics),
                ),
                _PlayerIcon(
                  Icons.queue_music_rounded,
                  label: context.l10n.queue,
                  on: panel == PlayerPanel.queue,
                  onPressed: () => onPanel(PlayerPanel.queue),
                ),
                _PlayerIcon(
                  asleep ? Icons.bedtime_rounded : Icons.bedtime_outlined,
                  label: context.l10n.sleepTimer,
                  on: asleep,
                  onPressed: () => showSleepTimer(context, player),
                ),
                if (context.app.platform case final AndroidPlatform platform)
                  ListenableBuilder(
                    listenable: context.app.settings,
                    builder: (context, _) {
                      final on = context.app.settings.floatingLyrics;
                      return _PlayerIcon(
                        on ? Icons.subtitles_rounded : Icons.subtitles_outlined,
                        label: context.l10n.floatingLyrics,
                        on: on,
                        onPressed: platform.floatingLyrics.toggle,
                      );
                    },
                  ),
                if (desktop) VolumeControl(player: player),
              ],
            ),
          ),
        ],
      );
    },
  );
}
