import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../artwork/artwork.dart';
import '../../artwork/colors.dart';
import '../../data/settings.dart';
import '../../platform/platform.dart';
import '../../playback/lyrics_controller.dart';
import '../../playback/player.dart';
import '../l10n.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'background.dart';
import 'controls.dart';
import 'full_player.dart';
import 'lyrics_view.dart';
import 'mini_player.dart';
import 'queue_view.dart';
import 'sheet_controller.dart';
import 'sheet_layout.dart';
import 'sheet_painter.dart';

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
    value: _sheet.page.place,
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
  late final _background = PlayerBackground(this, _artwork);
  SheetController get _sheet => widget.controller;

  @override
  void initState() {
    super.initState();
    _player.addListener(_onPlayer);
    _lyrics.addListener(_syncAwake);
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

  /// What is beside the cover where there is room for both.
  PlayerPage get _beside =>
      _sheet.page == PlayerPage.queue ? PlayerPage.queue : PlayerPage.lyrics;

  void _syncPage() {
    if (!mounted) return;
    _syncAwake();
    setState(() {});
    final to = _sheet.page.place;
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

  /// The background drifts only while music plays in view.
  void _syncDrift() {
    _background.drifts =
        _player.playing && !_sheet.calm && _sheet.open.value > 0.01;
  }

  // --- Gestures ------------------------------------------------------------

  double _dragFrom = 0;
  double _dragged = 0;
  bool _dragging = false;

  double get _travel => _layout().travel;

  /// How long a surface let go of would go on at its speed until it stood still, in seconds, were it a list on iOS.
  static const _glide = 0.5;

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
    _sheet.open.value + speed * _glide > 0.5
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

  /// Where the page was as the finger took it.
  double _turnedFrom = 0;

  void _onPageDown(DragDownDetails _) {
    if (_page.isMoving) _page.hold();
  }

  void _onPageDragStart(DragStartDetails _) {
    _turning = true;
    _turnedFrom = _page.value;
  }

  /// A press that held the turning page but never dragged it lets it go on.
  void _onPageCancel() {
    if (!_turning && _page.value != _page.target) _page.to(_page.target);
  }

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
    final from = _sheet.page.place;
    final speed =
        -d.velocity.pixelsPerSecond.dx / MediaQuery.sizeOf(context).width;
    final at = _page.value;
    final way = speed.sign;
    // A flick turns the page however short it is
    final near = speed.abs() < 0.7
        ? at.roundToDouble()
        : (at - _turnedFrom) * way > 0 && (from - at) * way >= 0
        ? from + way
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
          _background.swipedTo(blurred, side: forward ? 1 : -1);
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
    _player.removeListener(_onPlayer);
    _lyrics.removeListener(_syncAwake);
    _sheet.removeListener(_syncPage);
    _sheet.open.removeListener(_syncDrift);
    _settings.removeListener(_syncAwake);
    if (_awake) (_platform as AndroidPlatform).keepScreenOn(false);
    _page.dispose();
    _swipe.dispose();
    _pulse.dispose();
    _background.dispose();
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
    final phone = mode == SheetMode.phone;
    final mini = ClampedBar(
      child: mode == SheetMode.desktop
          ? DesktopMini(
              textStart: _layout().miniText,
              onQueue: () => _openPage(PlayerPage.queue),
              onLyrics: () => _openPage(PlayerPage.lyrics),
            )
          : PhoneMini(textStart: _layout().miniText),
    );
    final title = const ClampedBar(child: FullTitle());
    final seek = const ClampedBar(child: FullSeekBar());
    final transport = const RepaintBoundary(child: FullTransport());
    final compact = ClampedBar(
      child: PhoneMini(
        textStart: _layout().miniText,
        onTap: () => _sheet.page = PlayerPage.cover,
      ),
    );
    final next = ClampedBar(
      child: NextSong(onTap: () => _sheet.page = PlayerPage.queue),
    );
    final queue = RepaintBoundary(
      child: QueueView(
        heading: phone ? [const ShuffleButton(), const RepeatButton()] : null,
      ),
    );
    final lyrics = RepaintBoundary(child: _LyricsPage(mode: mode));
    final beside = AnimatedSwitcher(
      duration: Durations.medium1,
      child: KeyedSubtree(
        key: ValueKey(_beside),
        child: _beside == PlayerPage.queue ? queue : lyrics,
      ),
    );
    final header = ClampedBar(
      child: BesideHeader(page: _beside, onPage: (page) => _sheet.page = page),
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
                      child: CustomPaint(
                        painter: SheetPainter(
                          layout: l,
                          background: _background,
                          artwork: _artwork,
                          queue: _player.queue,
                          colors: theme.colorScheme,
                          swipe: _swipe,
                          pulse: _pulse,
                          calm: _sheet.calm,
                        ),
                      ),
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
                        ClipRect(clipper: AboveSeek(l), child: queue),
                      ),
                    if (l.panel(1).left < sheet.width)
                      place(
                        key: const ValueKey(PlayerPage.lyrics),
                        l.panel(1),
                        fade,
                        ClipRect(clipper: AboveSeek(l), child: lyrics),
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
                        child: PageDots(page: _page),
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
                      onHorizontalDragDown: l.open >= 0.5 && phone
                          ? _onPageDown
                          : null,
                      onHorizontalDragStart: l.open >= 0.5 && phone
                          ? _onPageDragStart
                          : null,
                      onHorizontalDragCancel: l.open >= 0.5 && phone
                          ? _onPageCancel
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

  void _openPage(PlayerPage page) {
    _sheet.page = page;
    _sheet.expand();
  }
}

/// The lyrics of the song, once they are read, as large as the space for them allows.
class _LyricsPage extends StatelessWidget {
  const _LyricsPage({required this.mode});

  final SheetMode mode;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<LyricsController>();
    final scale = context.select((Settings s) => s.lyricsScale);
    TextStyle scaled(TextStyle style) =>
        style.copyWith(fontSize: style.fontSize! * scale);
    final lyrics = controller.lyrics;
    final song = controller.song;
    final child = lyrics == null || song == null
        ? Center(
            key: ValueKey(controller.missing),
            child: controller.missing
                ? Text(
                    context.l10n.noLyrics,
                    style: context.text.titleMedium!.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                : null,
          )
        : LyricsView(
            key: ObjectKey(lyrics),
            song: song,
            lyrics: lyrics,
            style: scaled(switch (mode) {
              SheetMode.desktop => context.text.headlineLarge!,
              SheetMode.phone => context.text.headlineSmall!,
              SheetMode.landscape => context.text.titleLarge!,
            }),
            plainStyle: scaled(
              mode == SheetMode.landscape
                  ? context.text.titleMedium!
                  : context.text.titleLarge!,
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
