import 'dart:math' as math;
import 'dart:ui';

import 'tokens.dart';

enum SheetMode { phone, landscape, desktop }

/// The player's layout for a window, by Material 3's window size classes:
/// side by side from an expanded width, and side by side within the screen
/// where a phone held sideways is compact in height.
SheetMode sheetModeFor(Size size) {
  if (size.height < compactHeight) {
    return size.width > size.height ? SheetMode.landscape : SheetMode.phone;
  }
  return WindowClass.of(size.width).index >= WindowClass.expanded.index
      ? SheetMode.desktop
      : SheetMode.phone;
}

/// Material 3 Expressive's icon buttons the player is built of: a large
/// play button between narrow large skip buttons, and medium toggles.
abstract final class PlayerButtons {
  static const play = 96.0;
  static const skip = 64.0;
  static const toggle = 56.0;
  static const narrowToggle = 48.0;

  /// The row of shuffle, previous, play, next, and repeat.
  static const row = toggle * 2 + skip * 2 + play;

  /// The row with narrow toggles.
  static const snugRow = narrowToggle * 2 + skip * 2 + play;
}

/// Where everything on the player sits, as a pure function of its size, how
/// far it is open, and how far the lyrics or queue panel is shown.
class SheetLayout {
  SheetLayout({
    required this.size,
    required this.top,
    required this.bottom,
    required this.open,
    required this.panel,
  }) : mode = sheetModeFor(size);

  final Size size;

  /// Space taken by system bars.
  final double top;
  final double bottom;

  /// 0 for the mini player, 1 for the full one. Slightly outside while a
  /// finger overstretches it.
  final double open;

  /// 0 for the large cover alone, 1 with the panel shown.
  final double panel;
  final SheetMode mode;

  /// The phone's mini player: a small top app bar's height.
  static const miniHeight = Sizes.bar;

  /// The desktop's player bar: rows of compact controls and of the seek
  /// bar, each a dense target high.
  static const _desktopMiniHeight = Space.s * 2 + denseTarget * 2;

  /// Material's least target, made dense as it is for a pointer.
  static const denseTarget = Sizes.target - Space.s;

  static const margin = Space.s;

  double get _mini =>
      mode == SheetMode.desktop ? _desktopMiniHeight : miniHeight;

  /// Space to leave free for the mini player under other content.
  static double inset(Size size, double bottom) =>
      (sheetModeFor(size) == SheetMode.desktop
          ? _desktopMiniHeight
          : miniHeight) +
      margin * 2 +
      bottom;

  double get _t => open.clamp(0.0, 1.0);

  double _mix(double a, double b) => a + (b - a) * open;

  /// The distance a finger covers between closed and open.
  double get travel => size.height - _mini - margin - bottom;

  Rect get sheet {
    final width = _mix(size.width - margin * 2, size.width);
    return Rect.fromLTWH(
      (size.width - width) / 2,
      _mix(travel, 0),
      width,
      math.max(_mini, _mix(_mini, size.height)),
    );
  }

  /// The mini player's height.
  double get mini => _mini;

  /// The mini player's width.
  double get miniWidth => size.width - margin * 2;

  double get radius =>
      lerpDouble(
        Corner.large,
        mode == SheetMode.desktop ? 0 : Corner.extraLarge,
        _t,
      )! *
      // Square once it fills the screen, which has corners of its own.
      (1 - ((_t - 0.96) / 0.04).clamp(0.0, 1.0));

  double get miniOpacity => (1 - _t * 4).clamp(0.0, 1.0);
  double get fullOpacity => (_t * 2.5 - 1.4).clamp(0.0, 1.0);

  /// How far the controls still have to rise.
  double get rise => (1 - _t) * Space.xxxl;

  /// The space at the window's edges.
  double get _edge => WindowClass.of(size.width).margin;

  Rect get _miniCover {
    final side = _mini == miniHeight ? _mini - Space.s * 2 : Sizes.listImage;
    final inset = (_mini - side) / 2;
    return Rect.fromLTWH(inset, inset, side, side);
  }

  /// The mini player's text starts after its cover.
  double get miniText => _miniCover.right + Space.l;

  /// The seek bar with its times in the type of [timeLine], the row of
  /// large buttons, and the row of toggles.
  static const _controlsHeight =
      Sizes.target +
      timeLine +
      Space.s +
      PlayerButtons.play +
      Space.s +
      Sizes.target;

  /// A line of Material 3's small body type, which the times are in.
  static const timeLine = 16.0;

  /// The song's title and artist, in the type of [FullTitle].
  static const _titleHeight = 28.0 + 24.0 + Space.s;

  /// The close button along the top.
  static const _bar = Sizes.target + Space.s;

  /// The width of the desktop's column of cover, title and controls.
  double get _column => math.max(_desktopBig, PlayerButtons.row);

  /// The left pane while the panel shows, and the whole window otherwise.
  double get _paneWidth => lerpDouble(
    size.width - _edge * 2,
    (size.width - _edge * 2 - Space.xl) / 2,
    panel,
  )!;

  double get _desktopBig => math.min(
    (size.width - _edge * 2 - Space.xl) / 2,
    size.height - _edge * 2 - Space.l - _titleHeight - _controlsHeight,
  );

  double get _desktopLeft => _edge + (_paneWidth - _column) / 2;

  double get _desktopTop =>
      (size.height - _desktopBig - Space.l - _titleHeight - _controlsHeight) /
      2;

  /// The left edge of the right pane on a phone held sideways.
  double get _split => (size.width + Space.xl) / 2;

  Rect get _bigCover {
    switch (mode) {
      case SheetMode.desktop:
        return Rect.fromLTWH(
          _desktopLeft + (_column - _desktopBig) / 2,
          _desktopTop,
          _desktopBig,
          _desktopBig,
        );
      case SheetMode.landscape:
        final side = math.min(
          size.height - top - bottom - _edge * 2,
          _split - Space.xl - _edge * 2,
        );
        return Rect.fromLTWH(
          (_split - Space.xl - side) / 2,
          top + (size.height - top - bottom - side) / 2,
          side,
          side,
        );
      case SheetMode.phone:
        final above = top + _bar;
        final room = _controlsTop - _titleHeight - Space.l - above;
        final side = math.max(
          Sizes.listImage,
          math.min(size.width - _edge * 2, room),
        );
        return Rect.fromLTWH(
          (size.width - side) / 2,
          above + (room - side) / 2,
          side,
          side,
        );
    }
  }

  Rect get _panelCover => switch (mode) {
    SheetMode.desktop => _bigCover,
    _ => Rect.fromLTWH(_edge, top + Space.s, Sizes.listImage, Sizes.listImage),
  };

  /// The cover's place when open, whatever the state of opening.
  Rect get fullCover => Rect.lerp(_bigCover, _panelCover, panel)!;

  Rect get cover {
    final full = fullCover;
    return Rect.fromLTWH(
      _mix(_miniCover.left, full.left),
      _mix(_miniCover.top, full.top),
      _mix(_miniCover.width, full.width),
      _mix(_miniCover.height, full.height),
    );
  }

  /// Concentric with the mini player, and as round as a large surface when
  /// open, or as a list's image beside the panel.
  double get coverRadius => lerpDouble(
    Corner.large - Space.s,
    mode == SheetMode.desktop
        ? Corner.extraLarge
        : lerpDouble(Corner.extraLarge, Corner.small, panel)!,
    _t,
  )!;

  double get _controlsTop => size.height - bottom - _controlsHeight - _edge;

  /// Beside the small cover over the panel.
  Rect get _besideCover => Rect.fromLTWH(
    _panelCover.right + Space.l,
    _panelCover.center.dy - _titleHeight / 2,
    (mode == SheetMode.landscape ? _split - Space.xl : size.width - _edge) -
        _panelCover.right -
        Space.l,
    _titleHeight,
  );

  Rect get title {
    switch (mode) {
      case SheetMode.desktop:
        return Rect.fromLTWH(
          _desktopLeft,
          _desktopTop + _desktopBig + Space.l,
          _column,
          _titleHeight,
        );
      case SheetMode.landscape:
        return Rect.lerp(
          Rect.fromLTWH(
            _split,
            _landscapeTop,
            size.width - _split - _edge,
            _titleHeight,
          ),
          _besideCover,
          panel,
        )!;
      case SheetMode.phone:
        return Rect.lerp(
          Rect.fromLTWH(
            _edge,
            _controlsTop - _titleHeight - Space.l,
            size.width - _edge * 2,
            _titleHeight,
          ),
          _besideCover,
          panel,
        )!;
    }
  }

  double get _landscapeTop =>
      top +
      (size.height - top - bottom - _titleHeight - Space.l - _controlsHeight) /
          2;

  Rect get controls => switch (mode) {
    SheetMode.desktop => Rect.fromLTWH(
      _desktopLeft,
      _desktopTop + _desktopBig + Space.l + _titleHeight,
      _column,
      _controlsHeight,
    ),
    SheetMode.landscape => Rect.fromLTWH(
      _split,
      _landscapeTop + _titleHeight + Space.l,
      size.width - _split - _edge,
      _controlsHeight,
    ),
    SheetMode.phone => Rect.fromLTWH(
      _edge,
      _controlsTop,
      size.width - _edge * 2,
      _controlsHeight,
    ),
  };

  Rect get panelArea => switch (mode) {
    // The right pane's width throughout, sliding in as the left one
    // narrows.
    SheetMode.desktop => Rect.fromLTWH(
      _edge + _paneWidth + Space.xl,
      _edge,
      (size.width - _edge * 2 - Space.xl) / 2,
      size.height - _edge * 2,
    ),
    SheetMode.landscape => Rect.fromLTRB(
      _edge,
      _panelCover.bottom + Space.l,
      _split - Space.xl,
      size.height - bottom,
    ),
    SheetMode.phone => Rect.fromLTRB(
      _edge,
      _panelCover.bottom + Space.l,
      size.width - _edge,
      _controlsTop - Space.l,
    ),
  };
}
