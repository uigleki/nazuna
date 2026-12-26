import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode;
import 'package:provider/provider.dart';

import '../artwork/artwork.dart';
import '../artwork/colors.dart';
import '../artwork/covers.dart';
import '../data/collections.dart';
import '../data/settings.dart';
import '../library/song.dart';
import '../platform/platform.dart';
import '../playback/lyrics_controller.dart';
import '../playback/player.dart';
import '../playback/queue.dart';
import 'accent.dart';
import 'cover_box.dart';
import 'l10n.dart';
import 'lyrics_view.dart';
import 'menu.dart';
import 'motion.dart';
import 'queue_view.dart';
import 'seek_bar.dart';
import 'sheet_layout.dart';
import 'sleep_sheet.dart';
import 'song_actions.dart';
import 'speed_sheet.dart';
import 'theme.dart';
import 'tint.dart';
import 'tokens.dart';

/// Opens, closes, and turns the player, from wherever it is asked.
class SheetController extends ChangeNotifier {
  SheetController(TickerProvider vsync, this._settings)
    : open = SpringValue(vsync, spring: Springs.standardSlowSpatial);

  final SpringValue open;
  final Settings _settings;

  /// Set from the system's setting.
  bool calm = false;

  /// The page a phone shows, or what is beside the cover, which shows the lyrics where a phone would show the cover.
  PlayerPage get page => _settings.playerPage;
  set page(PlayerPage value) {
    _settings.playerPage = value;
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
  late final _settings = context.read<Settings>();
  late final _player = context.read<PlayerController>();
  late final _platform = context.read<AppPlatform>();
  late final _artwork = context.read<ArtworkController>();
  late final _lyrics = context.read<LyricsController>();
  late final _page = SpringValue(
    this,
    value: _placeOf(_sheet.page),
    spring: Springs.standardSlowSpatial,
  );
  late final _swipe = SpringValue(
    this,
    spring: Springs.standardSlowSpatial,
    tolerance: 0.3,
  );
  late final _pulse = SpringValue(
    this,
    value: 1,
    spring: Springs.expressiveFastSpatial,
  );
  late final _mix = AnimationController(
    vsync: this,
    value: 1,
    duration: Tint.duration,
  );
  static const _driftStep = Duration(milliseconds: 33);
  late final _drift = SlowTicker(
    () => _time.value += _driftStep.inMicroseconds / 1e6,
  );
  final _time = ValueNotifier(0.0);

  _Backdrop? _backdrop;
  bool _light = false;
  Color _empty = const Color(0x00000000);
  Color _shadow = const Color(0x00000000);
  ui.Image? _from;
  ui.Image? _to;

  final _fading = _Blend();
  final _swiping = _Blend();

  /// The background a swipe has just left, until its cover is out of view.
  /// The queue can't tell, as it may have been shuffled anew since.
  ({ui.Image image, double side})? _left;
  final _leaving = _Blend();
  SheetController get _sheet => widget.controller;

  @override
  void initState() {
    super.initState();
    _Backdrop.load().then((backdrop) {
      if (!mounted) return backdrop.dispose();
      setState(() => _backdrop = backdrop);
    });
    _to = _artwork.current?.blurred;
    _artwork.addListener(_onArtwork);
    _player.addListener(_onPlayer);
    _lyrics.addListener(_syncPage);
    _sheet.addListener(_syncPage);
    _sheet.open.addListener(_syncDrift);
    _settings.addListener(_syncAwake);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depends on the size, which decides how pages change
    _syncPage();
    _syncDrift();
  }

  SheetMode get _mode => sheetModeFor(MediaQuery.sizeOf(context));

  static double _placeOf(PlayerPage page) => page.index - 1.0;

  /// What is beside the cover where there is room for both.
  PlayerPage get _beside =>
      _sheet.page == PlayerPage.queue ? PlayerPage.queue : PlayerPage.lyrics;

  void _syncPage() {
    if (!mounted) return;
    _syncAwake();
    setState(() {});
    final to = _placeOf(_sheet.page);
    final dragged = _turning && _mode == SheetMode.phone && _sheet.isOpen;
    final settled = _page.value == to || _page.isMoving || dragged;
    if (_page.target == to && settled) return;
    _turning = false;
    if (_mode != SheetMode.phone || _sheet.calm || _sheet.open.value < 0.01) {
      _page.jump(to);
    } else {
      _page.to(to);
    }
  }

  bool _awake = false;

  void _syncAwake() {
    if (_platform is! AndroidPlatform) return;
    final awake =
        _settings.keepScreenOn &&
        _player.playing &&
        _sheet.isOpen &&
        _lyrics.lyrics != null &&
        (_mode == SheetMode.phone ? _sheet.page : _beside) == PlayerPage.lyrics;
    if (awake == _awake) return;
    _awake = awake;
    _platform.keepScreenOn(awake);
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
    final next = _artwork.current?.blurred;
    if (identical(next, _to)) return;
    _from = _shown(_fading);
    _to = next;
    _mix.forward(from: 0);
  }

  /// The background without a swipe, even halfway through a fade.
  ui.Image? _shown(_Blend blend) {
    final from = _from;
    final to = _to;
    return from == null || to == null || _mix.value == 1
        ? to
        : blend.draw(from, to, Tint.curve.transform(_mix.value));
  }

  /// What the background is between, and how far.
  /// A swipe takes it to the neighbor's as far as it takes the cover.
  (ui.Image from, ui.Image to, double mix)? get _background {
    final to = _to;
    if (to == null) return null;
    final swipe = _sheet.calm ? 0.0 : _swipe.value;
    if (swipe.sign != _left?.side) _left = null;
    final queue = _player.queue;
    final neighbor = swipe == 0
        ? null
        : _left?.image ??
              _artwork
                  .of((swipe > 0 ? queue.preceding : queue.following)?.song)
                  ?.blurred;
    return neighbor == null
        ? (_from ?? to, to, Tint.curve.transform(_mix.value))
        : (
            _shown(_swiping)!,
            neighbor,
            (swipe.abs() / _layout().sheet.width).clamp(0.0, 1.0),
          );
  }

  /// The background drifts only while music plays in view.
  void _syncDrift() {
    final run = _player.playing && !_sheet.calm && _sheet.open.value > 0.01;
    _drift.step = run ? _driftStep : null;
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

  /// Whether a finger holds the page.
  /// Closing the player or turning the phone takes it away without an end to the drag.
  bool _turning = false;

  void _onPageDragStart(DragStartDetails _) => _turning = true;

  void _onPageDrag(DragUpdateDetails d) {
    if (!_turning) return;
    final by = -d.delta.dx / MediaQuery.sizeOf(context).width;
    final at = _page.value + by;
    final past = at.abs() > 1 && at.abs() > _page.value.abs();
    _page.value = past ? _page.value + by * 0.25 : at;
  }

  void _onPageDragEnd(DragEndDetails d) {
    if (!_turning) return;
    _turning = false;
    final from = _placeOf(_sheet.page);
    final speed =
        -d.velocity.pixelsPerSecond.dx / MediaQuery.sizeOf(context).width;
    final at = _page.value;
    // A flick turns the page however short it is
    final near = speed.abs() < 0.7
        ? at.roundToDouble()
        : speed > 0
        ? at.ceilToDouble()
        : at.floorToDouble();
    final to = near
        .clamp(math.max(-1.0, from - 1), math.min(1.0, from + 1))
        .toDouble();
    _sheet.calm ? _page.jump(to) : _page.to(to, velocity: speed);
    _sheet.page = PlayerPage.values[to.round() + 1];
  }

  void _onSwipe(DragUpdateDetails d) {
    final at = _swipe.value + d.delta.dx;
    final blocked = at > 0
        ? _player.queue.preceding == null
        : _player.queue.following == null;
    _swipe.value = blocked ? _swipe.value + d.delta.dx * 0.25 : at;
  }

  void _onSwipeEnd(DragEndDetails d) {
    final speed = d.velocity.pixelsPerSecond.dx;
    final pitch = _layout().sheet.width;
    final glide = _swipe.value + speed * 0.15;
    final enough = math.min(110, pitch * 0.4);
    if (glide.abs() > enough && glide.sign == _swipe.value.sign) {
      final forward = glide < 0;
      final target = forward
          ? _player.queue.following
          : _player.queue.preceding;
      if (target != null) {
        final blurred = _artwork.of(target.song)?.blurred;
        if (blurred != null && !_sheet.calm) {
          // The swipe itself brings the new background, so nothing is left to fade
          final image = _shown(_leaving);
          _left = image == null ? null : (image: image, side: forward ? 1 : -1);
          _to = blurred;
          _mix.value = 1;
        }
        forward ? _player.next() : _player.back();
        // The neighbor becomes the current cover without moving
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
      page: _page.value,
      textScaler: media.textScaler.clamp(
        maxScaleFactor: SheetLayout.largestText(media.size),
      ),
    );
  }

  @override
  void dispose() {
    _artwork.removeListener(_onArtwork);
    _player.removeListener(_onPlayer);
    _lyrics.removeListener(_syncPage);
    _sheet.removeListener(_syncPage);
    _sheet.open.removeListener(_syncDrift);
    _settings.removeListener(_syncAwake);
    if (_awake) (_platform as AndroidPlatform).keepScreenOn(false);
    _page.dispose();
    _swipe.dispose();
    _pulse.dispose();
    _mix.dispose();
    _drift.dispose();
    _time.dispose();
    _backdrop?.dispose();
    _fading.dispose();
    _swiping.dispose();
    _leaving.dispose();
    super.dispose();
  }

  /// The app's themes without pure black, as the colors of the cover are behind it all.
  static final _themes = {
    for (final brightness in Brightness.values)
      brightness: appTheme(neutralScheme(brightness)),
  };

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    final theme = _themes[Theme.of(context).brightness]!;
    _light = theme.brightness == Brightness.light;
    _empty = theme.colorScheme.surfaceContainerHighest;
    _shadow = theme.colorScheme.shadow;
    final phone = mode == SheetMode.phone;
    final mini = _Bar(
      child: mode == SheetMode.desktop
          ? _DesktopMini(
              player: _player,
              textStart: _layout().miniText,
              onQueue: () => _openPage(PlayerPage.queue),
              onLyrics: () => _openPage(PlayerPage.lyrics),
            )
          : _PhoneMini(player: _player, textStart: _layout().miniText),
    );
    final title = _Bar(child: _FullTitle(player: _player));
    final seek = _Bar(child: _Seek(player: _player));
    final transport = RepaintBoundary(child: _FullTransport(player: _player));
    final compact = _Bar(
      child: _PhoneMini(
        player: _player,
        textStart: _layout().miniText,
        onTap: () => _sheet.page = PlayerPage.cover,
      ),
    );
    final next = _Bar(
      child: _Next(
        player: _player,
        onTap: () => _sheet.page = PlayerPage.queue,
      ),
    );
    final queue = RepaintBoundary(child: _buildPage(theme, PlayerPage.queue));
    final lyrics = RepaintBoundary(child: _buildPage(theme, PlayerPage.lyrics));
    final beside = AnimatedSwitcher(
      duration: Durations.medium1,
      child: KeyedSubtree(
        key: ValueKey(_beside),
        child: _beside == PlayerPage.queue ? queue : lyrics,
      ),
    );
    final header = _Bar(
      child: _Header(
        page: _beside,
        onPage: (page) => _sheet.page = page,
        player: _player,
      ),
    );
    final top = IconButton(
      tooltip: context.l10n.closePlayer,
      onPressed: _sheet.collapse,
      icon: const Icon(Icons.keyboard_arrow_down_rounded),
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Theme(
      data: theme,
      child: IconTheme(
        data: IconThemeData(color: theme.colorScheme.onSurface),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: theme.colorScheme.onSurface),
          child: AnimatedBuilder(
            animation: Listenable.merge([_sheet.open, _page]),
            builder: (context, _) {
              final l = _layout();
              final sheet = l.sheet;
              final fade = l.fullOpacity;
              Widget place(
                Rect rect,
                double opacity,
                Widget child, {
                Key? key,
              }) => Positioned(
                key: key,
                left: rect.left,
                top: rect.top,
                width: _steady(rect.width),
                height: _steady(rect.height),
                child: Transform.translate(
                  offset: Offset(0, l.rise),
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
                  Positioned.fromRect(
                    rect: Rect.fromLTWH(0, 0, l.miniWidth, l.mini),
                    child: _Faded(opacity: l.miniOpacity, child: mini),
                  ),
                  if (phone) ...[
                    // Pages out of view aren't built at all
                    if (l.panel(-1).right > 0)
                      place(
                        key: const ValueKey(PlayerPage.queue),
                        l.panel(-1),
                        fade,
                        ClipRect(clipper: _AboveSeek(l), child: queue),
                      ),
                    if (l.panel(1).left < sheet.width)
                      place(
                        key: const ValueKey(PlayerPage.lyrics),
                        l.panel(1),
                        fade,
                        ClipRect(clipper: _AboveSeek(l), child: lyrics),
                      ),
                    place(
                      key: const ValueKey('next'),
                      l.next,
                      fade * l.largeOpacity,
                      next,
                    ),
                    place(
                      key: const ValueKey('compact'),
                      l.compact,
                      fade * l.compactOpacity,
                      compact,
                    ),
                  ] else ...[
                    place(
                      key: const ValueKey('beside'),
                      l.panel(0),
                      fade,
                      beside,
                    ),
                    place(
                      key: const ValueKey('header'),
                      l.header,
                      fade,
                      header,
                    ),
                  ],
                  place(
                    key: const ValueKey('transport'),
                    l.transport,
                    fade * l.largeOpacity,
                    transport,
                  ),
                  place(key: const ValueKey('seek'), l.seek, fade, seek),
                  place(
                    key: const ValueKey('title'),
                    l.title,
                    l.away == 1 ? 0 : fade,
                    title,
                  ),
                  if (phone)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: l.top + Space.s,
                      height: Sizes.target,
                      child: _Faded(
                        opacity: fade,
                        child: _PageDots(page: _page),
                      ),
                    ),
                  Positioned(
                    left: Space.s,
                    top: l.top + Space.s,
                    child: _Faded(opacity: fade, child: top),
                  ),
                  Positioned.fromRect(
                    rect: l.cover,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: !_sheet.isOpen
                          ? _sheet.expand
                          : phone
                          ? () => _sheet.page = _sheet.page == PlayerPage.cover
                                ? PlayerPage.lyrics
                                : PlayerPage.cover
                          : null,
                      child: Semantics(
                        image: true,
                        label:
                            phone &&
                                _sheet.isOpen &&
                                _sheet.page == PlayerPage.cover
                            ? context.l10n.lyrics
                            : context.l10n.cover,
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
                      onHorizontalDragStart: l.open >= 0.5 && phone
                          ? _onPageDragStart
                          : null,
                      onHorizontalDragUpdate: l.open < 0.5
                          ? _onSwipe
                          : phone
                          ? _onPageDrag
                          : null,
                      onHorizontalDragEnd: l.open < 0.5
                          ? _onSwipeEnd
                          : phone
                          ? _onPageDragEnd
                          : null,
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
    SheetMode.desktop => context.text.headlineLarge!,
    SheetMode.phone => context.text.headlineSmall!,
    SheetMode.landscape => context.text.titleLarge!,
  };

  TextStyle _scaled(TextStyle style) =>
      style.copyWith(fontSize: style.fontSize! * _settings.lyricsScale);

  void _openPage(PlayerPage page) {
    _sheet.page = page;
    _sheet.expand();
  }

  Widget _buildPage(ThemeData theme, PlayerPage page) {
    if (page == PlayerPage.queue) {
      return QueueView(
        player: _player,
        heading: _mode == SheetMode.phone
            ? [_ShuffleButton(player: _player), _RepeatButton(player: _player)]
            : null,
      );
    }
    final lyrics = _lyrics.lyrics;
    final song = _lyrics.song;
    final child = lyrics == null || song == null
        ? Center(
            key: ValueKey(_lyrics.missing),
            child: _lyrics.missing
                ? Text(
                    context.l10n.noLyrics,
                    style: context.text.titleMedium!.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                : null,
          )
        : ListenableBuilder(
            key: ObjectKey(lyrics),
            listenable: _settings,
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
    return AnimatedSwitcher(duration: Durations.medium1, child: child);
  }
}

/// A rect that moves loses the last digits of its size, and all that is in it, such as every line of the lyrics, would be laid out again for them.
double _steady(double size) => (size * 1024).round() / 1024;

/// Fades a child, and takes it out of hit testing, animation, and the accessibility tree while it can't be seen.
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
            // Not a still picture, which would keep what changed out of view as it was until the fade ends
            child: Opacity(opacity: opacity, child: child),
          ),
        ),
      ),
    );
  }
}

/// Two backgrounds in one, as the shader fades between no more than two.
class _Blend {
  ui.Image? _image;

  /// Replaces what was drawn before, which may itself be [from].
  ui.Image draw(ui.Image from, ui.Image to, double mix) {
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawImage(from, Offset.zero, Paint())
      ..drawImage(
        to,
        Offset.zero,
        Paint()..color = Colors.black.withValues(alpha: mix),
      );
    final picture = recorder.endRecording();
    final blended = picture.toImageSync(to.width, to.height);
    picture.dispose();
    _image?.dispose();
    return _image = blended;
  }

  void dispose() => _image?.dispose();
}

/// The drifting colors behind the player.
/// They are so soft that a tiny picture holds all of them, and filling the window from it takes a fraction of the time.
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

/// Draws the background and the covers, which change on every frame, without building or laying out widgets.
class _SheetPainter extends CustomPainter {
  _SheetPainter(this.state, this.l)
    : super(
        repaint: Listenable.merge([
          state._swipe,
          state._pulse,
          state._mix,
          state._time,
          state._artwork,
        ]),
      );

  final _PlayerSheetState state;
  final SheetLayout l;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(l.radius));
    if (l.open < 1) {
      // Material 3's level 3, as other floating bars are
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
    final background = state._background;
    final backdrop = state._backdrop;
    final paint = Paint();
    if (background == null || backdrop == null) {
      paint.color = state._empty;
    } else {
      final (from, to, mix) = background;
      paint.shader = backdrop.draw(
        size: shape.outerRect.size,
        // Starts away from zero, where the picture would be undistorted
        time: state._time.value + 20,
        from: from,
        to: to,
        mix: mix,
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
    final swipe = state._swipe.value;
    final open = l.open.clamp(0.0, 1.0);
    final pulse = 1 + (state._pulse.value - 1) * open * (1 - l.away);
    final artwork = state._artwork;
    final queue = state._player.queue;

    void draw(Song? song, Artwork? art, Rect slot, double scale, double round) {
      if (art == null && song == null || slot.width < 1) return;
      final box = Rect.fromCenter(
        center: slot.center,
        width: slot.width * scale,
        height: slot.height * scale,
      );
      final radius = Radius.circular(round * scale);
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

    final pitch = l.sheet.width;
    final slot = l.cover;
    final round = l.coverRadius();
    if (swipe > 0.5) {
      final song = queue.preceding?.song;
      draw(song, artwork.of(song), slot.translate(swipe - pitch, 0), 1, round);
    } else if (swipe < -0.5) {
      final song = queue.following?.song;
      draw(song, artwork.of(song), slot.translate(swipe + pitch, 0), 1, round);
    }
    final song = queue.current?.song;
    final art = artwork.of(song) ?? artwork.current;
    draw(song, art, slot.translate(swipe, 0), pulse, round);
    final second = l.secondCover;
    if (second == null || l.compactOpacity == 0) return;
    canvas.saveLayer(
      // With room for its shadow
      second.inflate(Space.xxxl * 2),
      Paint()..color = Colors.black.withValues(alpha: l.compactOpacity),
    );
    draw(song, art, second, 1, l.coverRadius(small: true));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SheetPainter oldDelegate) => true;
}

/// Keeps a page from showing behind the seek bar, which is still on its way down while the page comes in.
class _AboveSeek extends CustomClipper<Rect> {
  _AboveSeek(this.l);

  final SheetLayout l;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, l.seek.top - l.panel(0).top);

  @override
  bool shouldReclip(_AboveSeek oldClipper) => true;
}

/// Marks the page among the others, and follows the finger from one to the next.
class _PageDots extends StatelessWidget {
  const _PageDots({required this.page});

  final SpringValue page;

  @override
  Widget build(BuildContext context) {
    final rest = context.onPlayer.withValues(alpha: 0.24);
    return Accent.builder(
      builder: (context) {
        final color = Theme.of(context).colorScheme.primary;
        return AnimatedBuilder(
          animation: page,
          builder: (context, _) => Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final each in PlayerPage.values)
                TabPageSelectorIndicator(
                  backgroundColor: Color.lerp(
                    rest,
                    color,
                    math.max(
                      0,
                      1 - (page.value - _PlayerSheetState._placeOf(each)).abs(),
                    ),
                  )!,
                  borderColor: color,
                  borderStyle: BorderStyle.none,
                  size: Space.s,
                ),
            ],
          ),
        );
      },
    );
  }
}

// --- Controls --------------------------------------------------------------

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.player, required this.size});

  final PlayerController player;
  final ButtonSizeVariant size;

  @override
  Widget build(BuildContext context) {
    final playing = player.playing;
    return Accent.builder(
      builder: (context) => IconButton.filled(
        tooltip: playing ? context.l10n.pause : context.l10n.play,
        onPressed: player.toggle,
        isSelected: playing,
        style: IconButton.styleFrom(
          sizeVariant: size,
          visualDensity: VisualDensity.standard,
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          backgroundColor: Theme.of(context).colorScheme.primary,
        ),
        icon: AnimatedSwitcher(
          duration: Durations.short4,
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: Tween(begin: 0.6, end: 1.0).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: Icon(
            playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            key: ValueKey(playing),
          ),
        ),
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

  /// Whether a toggle is on.
  /// Null for plain buttons.
  final bool? on;

  @override
  Widget build(BuildContext context) {
    // Told apart by how dark they are, which needs no eye for color
    final color = on == false
        ? context.onPlayer.withValues(alpha: 0.5)
        : context.onPlayer;
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      isSelected: on,
      style: IconButton.styleFrom(
        sizeVariant: size,
        iconButtonWidth: width,
        foregroundColor: color,
      ),
      icon: Tint(
        scheme: Theme.of(context).colorScheme,
        color: onPressed == null
            ? context.onPlayer.withValues(alpha: 0.38)
            : color,
        builder: (_, color) => Icon(icon, color: color),
      ),
    );
  }
}

class _ShuffleButton extends StatelessWidget {
  const _ShuffleButton({
    required this.player,
    this.size = ButtonSizeVariant.small,
    this.width = IconButtonWidthVariant.standard,
  });

  final PlayerController player;
  final ButtonSizeVariant size;
  final IconButtonWidthVariant width;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final on = player.queue.shuffle;
      return _PlayerIcon(
        Icons.shuffle_rounded,
        label: on ? context.l10n.shuffleOn : context.l10n.shuffleOff,
        size: size,
        width: width,
        on: on,
        onPressed: () => player.shuffle = !on,
      );
    },
  );
}

class _RepeatButton extends StatelessWidget {
  const _RepeatButton({
    required this.player,
    this.size = ButtonSizeVariant.small,
    this.width = IconButtonWidthVariant.standard,
  });

  final PlayerController player;
  final ButtonSizeVariant size;
  final IconButtonWidthVariant width;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final repeat = player.queue.repeat;
      return _PlayerIcon(
        repeat == RepeatMode.one
            ? Icons.repeat_one_rounded
            : Icons.repeat_rounded,
        label: switch (repeat) {
          RepeatMode.off => context.l10n.repeatOff,
          RepeatMode.all => context.l10n.repeatAll,
          RepeatMode.one => context.l10n.repeatOne,
        },
        size: size,
        width: width,
        on: repeat != RepeatMode.off,
        onPressed: player.cycleRepeat,
      );
    },
  );
}

/// Shuffle, previous, play, next and repeat: a large play button between narrow large skip buttons, or all a size smaller where there is no room.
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
    _ShuffleButton(player: player, size: toggle, width: toggleWidth),
    _PlayerIcon(
      Icons.skip_previous_rounded,
      label: l10n.previous,
      size: skip,
      width: IconButtonWidthVariant.narrow,
      onPressed: player.song == null ? null : player.previous,
    ),
    _PlayButton(player: player, size: play),
    _PlayerIcon(
      Icons.skip_next_rounded,
      label: l10n.next,
      size: skip,
      width: IconButtonWidthVariant.narrow,
      onPressed: queue.following == null ? null : player.next,
    ),
    _RepeatButton(player: player, size: toggle, width: toggleWidth),
  ];
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.song});

  final Song? song;

  @override
  Widget build(BuildContext context) {
    final collections = context.read<Collections>();
    return ListenableBuilder(
      listenable: collections,
      builder: (context, _) {
        final song = this.song;
        final on = song != null && collections.isFavorite(song);
        return Accent.builder(
          builder: (context) => IconButton(
            tooltip: on
                ? context.l10n.removeFromFavorites
                : context.l10n.addToFavorites,
            onPressed: song == null
                ? null
                : () => collections.toggleFavorite(song),
            icon: IconTheme.merge(
              // From outside of the button, which fades the theme within it
              data: IconThemeData(color: Theme.of(context).colorScheme.primary),
              child: AnimatedSwitcher(
                duration: Durations.medium1,
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Icon(
                  on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  key: ValueKey(on),
                  color: on
                      ? null
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A part with a height of its own, whose text grows only as far as that does.
class _Bar extends StatelessWidget {
  const _Bar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: SheetLayout.largestText(MediaQuery.sizeOf(context)),
      child: child,
    ),
  );
}

/// The mini player, which stays as it is under the open player's queue and lyrics.
class _PhoneMini extends StatelessWidget {
  const _PhoneMini({required this.player, required this.textStart, this.onTap});

  final PlayerController player;

  /// Where the text starts, after the cover the sheet draws.
  final double textStart;

  /// What the song does when tapped.
  final VoidCallback? onTap;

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
              child: GestureDetector(
                behavior: onTap == null ? null : HitTestBehavior.opaque,
                onTap: onTap,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: song == null
                      ? Text(context.l10n.nothingPlaying)
                      : SongText(song),
                ),
              ),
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
        // Spotify's player bar: the controls in the middle two fifths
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
                        : SongText(song),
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

class VolumeControl extends StatefulWidget {
  const VolumeControl({
    super.key,
    required this.player,
    this.folds = false,
    this.room = true,
  });

  final PlayerController player;

  /// Whether the slider only shows while pointed at or focused.
  final bool folds;

  /// Whether the slider fits when unfolded.
  final bool room;

  @override
  State<VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<VolumeControl> {
  bool _hovered = false;
  bool _focused = false;

  /// A drag may leave the control.
  bool _held = false;

  PlayerController get _player => widget.player;

  Widget _slider(BuildContext context) => SizedBox(
    width: _volumeWidth,
    child: Accent(
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          inactiveTrackColor: context.onPlayer.withValues(alpha: 0.24),
          trackHeight: 8,
          thumbSize: WidgetStateProperty.resolveWith(
            (states) => Size(states.contains(WidgetState.pressed) ? 2 : 4, 24),
          ),
        ),
        child: Slider(
          value: _player.volume,
          onChanged: _player.setVolume,
          onChangeStart: (_) => setState(() => _held = true),
          onChangeEnd: (_) => setState(() => _held = false),
          semanticFormatterCallback: (v) =>
              context.l10n.volumePercent((v * 100).round()),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _player,
    builder: (context, _) {
      final volume = _player.volume;
      final button = _PlayerIcon(
        volume == 0
            ? Icons.volume_off_rounded
            : volume < 0.5
            ? Icons.volume_down_rounded
            : Icons.volume_up_rounded,
        label: volume == 0 ? context.l10n.unmute : context.l10n.mute,
        onPressed: _player.toggleMute,
      );
      final slider = _slider(context);
      return Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent) return;
          GestureBinding.instance.pointerSignalResolver.register(
            event,
            (_) =>
                _player.setVolume(_player.volume - event.scrollDelta.dy / 1000),
          );
        },
        child: !widget.folds
            ? Row(mainAxisSize: MainAxisSize.min, children: [button, slider])
            : Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: (on) => setState(() => _focused = on),
                child: MouseRegion(
                  onEnter: (_) => setState(() => _hovered = true),
                  onExit: (_) => setState(() => _hovered = false),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRect(
                        child: AnimatedAlign(
                          alignment: AlignmentDirectional.centerEnd,
                          widthFactor:
                              widget.room && (_hovered || _focused || _held)
                              ? 1
                              : 0,
                          duration: Durations.short4,
                          curve: Curves.easeOutCubic,
                          child: slider,
                        ),
                      ),
                      button,
                    ],
                  ),
                ),
              ),
      );
    },
  );
}

class _FullTitle extends StatelessWidget {
  const _FullTitle({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // The menu tells whether the floating lyrics are on
    listenable: Listenable.merge([player, context.read<Settings>()]),
    builder: (context, _) {
      final song = player.song;
      if (song == null) return const SizedBox.shrink();
      return Row(
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: Durations.medium1,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
              child: SongText(
                song,
                key: ValueKey(song.version),
                // Material 3 Expressive's emphasized title
                titleStyle: context.text.titleLarge!.copyWith(
                  fontWeight: FontWeight.w500,
                ),
                artistStyle: context.text.bodyLarge!.copyWith(
                  color: context.onPlayerDim,
                ),
              ),
            ),
          ),
          FavoriteButton(song: song),
          SongMenuButton(
            song: song,
            color: context.onPlayer,
            extra: _playerActions(context, player),
          ),
        ],
      );
    },
  );
}

/// What the player's menu has besides the song's.
List<MenuAction> _playerActions(BuildContext context, PlayerController player) {
  final settings = context.read<Settings>();
  final platform = context.read<AppPlatform>();
  final l10n = context.l10n;
  return [
    MenuAction(
      Icons.bedtime_outlined,
      l10n.sleepTimer,
      () => showSleepTimer(context, player),
    ),
    MenuAction(
      Icons.speed_rounded,
      l10n.playbackSpeed,
      () => showSpeed(context, player),
    ),
    if (platform case final AndroidPlatform platform)
      MenuAction(
        settings.floatingLyrics
            ? Icons.check_rounded
            : Icons.subtitles_outlined,
        l10n.floatingLyrics,
        platform.floatingLyrics.toggle,
      ),
  ];
}

/// The seek bar, with what is out of the ordinary between its times.
class _Seek extends StatelessWidget {
  const _Seek({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      SeekBar(player: player),
      Positioned(
        left: Sizes.target,
        right: Sizes.target,
        // Higher than the line of the times it is centered on, for touches
        bottom: -Space.xs,
        height: context.lineHeight(context.text.bodySmall!) + Space.s,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _SpeedStatus(player: player),
            Flexible(child: _SleepStatus(player: player)),
          ],
        ),
      ),
    ],
  );
}

/// How fast the music plays, unless that is normal.
class _SpeedStatus extends StatelessWidget {
  const _SpeedStatus({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) => player.speed == 1
        ? const SizedBox.shrink()
        : _Status(
            Icons.speed_rounded,
            speedLabel(player.speed),
            label: context.l10n.playbackSpeed,
            onTap: () => showSpeed(context, player),
          ),
  );
}

/// How long until the sleep timer stops the music, while it is on.
class _SleepStatus extends StatefulWidget {
  const _SleepStatus({required this.player});

  final PlayerController player;

  @override
  State<_SleepStatus> createState() => _SleepStatusState();
}

class _SleepStatusState extends State<_SleepStatus> {
  late final _clock = SlowTicker(() => setState(() {}));

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_update);
    _update();
  }

  void _update() {
    _clock.step = widget.player.sleepAt == null
        ? null
        : const Duration(seconds: 1);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.player.removeListener(_update);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final at = player.sleepAt;
    if (at == null && !player.stopsAfterCurrent) return const SizedBox.shrink();
    return _Status(
      Icons.bedtime_rounded,
      at == null
          ? context.l10n.endOfThisSong
          : context.l10n.minutes(
              (at.difference(clock.now()).inSeconds / 60).ceil(),
            ),
      label: context.l10n.sleepTimer,
      onTap: () => showSleepTimer(context, player),
    );
  }
}

/// Something out of the ordinary, which leads to where it is set.
class _Status extends StatelessWidget {
  const _Status(
    this.icon,
    this.text, {
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Corner.small),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.xs,
            children: [
              Accent.builder(
                builder: (context) => Icon(
                  icon,
                  size: 14,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium!.copyWith(
                    color: context.onPlayer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullTransport extends StatelessWidget {
  const _FullTransport({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final large = box.maxWidth >= PlayerButtons.snugRow;
      return ListenableBuilder(
        listenable: player,
        builder: (context, _) => FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: math.max(box.maxWidth, PlayerButtons.leastRow),
            child: Row(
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
            ),
          ),
        ),
      );
    },
  );
}

/// The song after this one, which leads to the rest of the queue.
class _Next extends StatelessWidget {
  const _Next({required this.player, required this.onTap});

  final PlayerController player;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final song = player.queue.following?.song;
      return Tooltip(
        message: context.l10n.queue,
        child: Material(
          color: context.onPlayer.withValues(alpha: 0.08),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                Space.l,
                0,
                Space.l,
                MediaQuery.viewPaddingOf(context).bottom,
              ),
              child: Row(
                spacing: Space.m,
                children: [
                  if (song == null)
                    SizedBox.square(
                      dimension: Sizes.target,
                      child: Icon(
                        Icons.queue_music_rounded,
                        color: context.onPlayerDim,
                      ),
                    )
                  else
                    CoverBox(song, size: Sizes.target, radius: Corner.small),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song == null ? context.l10n.queue : context.l10n.next,
                          style: context.text.bodySmall!.copyWith(
                            color: context.onPlayerDim,
                          ),
                        ),
                        Text(
                          song?.title ?? context.l10n.lastSong,
                          locale: song == null ? null : songLocale(song),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyLarge!.copyWith(
                            color: context.onPlayer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Over what is beside the cover: the choice of it, and the volume.
class _Header extends StatelessWidget {
  const _Header({
    required this.page,
    required this.onPage,
    required this.player,
  });

  final PlayerPage page;
  final ValueChanged<PlayerPage> onPage;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          const SizedBox(width: Space.s),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SegmentedButton<PlayerPage>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  foregroundColor: context.onPlayerDim,
                  selectedForegroundColor: context.onPlayer,
                  selectedBackgroundColor: context.onPlayer.withValues(
                    alpha: 0.12,
                  ),
                  side: BorderSide(
                    color: context.onPlayer.withValues(alpha: 0.24),
                  ),
                ),
                segments: [
                  ButtonSegment(
                    value: PlayerPage.queue,
                    label: Text(l10n.queue, softWrap: false),
                  ),
                  ButtonSegment(
                    value: PlayerPage.lyrics,
                    label: Text(l10n.lyrics, softWrap: false),
                  ),
                ],
                selected: {page},
                onSelectionChanged: (chosen) => onPage(chosen.single),
              ),
            ),
          ),
          if (context.read<AppPlatform>() is DesktopPlatform)
            VolumeControl(
              player: player,
              folds: true,
              room: box.maxWidth >= 400,
            ),
        ],
      ),
    );
  }
}
