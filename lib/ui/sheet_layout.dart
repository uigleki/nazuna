import 'dart:math' as math;
import 'dart:ui';

enum SheetMode { phone, landscape, desktop }

SheetMode sheetModeFor(Size size) {
  if (size.width >= 760 && size.height >= 520) return SheetMode.desktop;
  return size.width > size.height && size.height < 520
      ? SheetMode.landscape
      : SheetMode.phone;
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

  static const miniHeight = 64.0;
  static const _desktopMiniHeight = 76.0;
  static const _margin = 10.0;

  double get _mini =>
      mode == SheetMode.desktop ? _desktopMiniHeight : miniHeight;

  /// Space to leave free for the mini player under other content.
  static double inset(Size size, double bottom) =>
      (sheetModeFor(size) == SheetMode.desktop
          ? _desktopMiniHeight
          : miniHeight) +
      _margin * 2 +
      bottom;

  double get _t => open.clamp(0.0, 1.0);

  double _mix(double a, double b) => a + (b - a) * open;

  /// The distance a finger covers between closed and open.
  double get travel => size.height - _mini - _margin - bottom;

  Rect get sheet {
    final width = _mix(size.width - _margin * 2, size.width);
    return Rect.fromLTWH(
      (size.width - width) / 2,
      _mix(travel, 0),
      width,
      math.max(_mini, _mix(_mini, size.height)),
    );
  }

  double get radius =>
      lerpDouble(20, mode == SheetMode.desktop ? 0 : 28, _t)! *
      // Square once it fills the screen, which has corners of its own.
      (1 - ((_t - 0.96) / 0.04).clamp(0.0, 1.0));

  double get miniOpacity => (1 - _t * 4).clamp(0.0, 1.0);
  double get fullOpacity => (_t * 2.5 - 1.4).clamp(0.0, 1.0);

  /// How far the controls still have to rise.
  double get rise => (1 - _t) * 60;

  Rect get _miniCover {
    final side = _mini - 16;
    return Rect.fromLTWH(8, 8, side, side);
  }

  double get _controlsHeight => mode == SheetMode.desktop ? 178 : 208;
  static const _titleHeight = 60.0;

  double get _desktopBig =>
      math.min(size.width * 0.34, size.height - _controlsHeight - 170);

  double get _desktopLeft => lerpDouble(
    (size.width - _desktopColumn) / 2,
    math.max(48, size.width * 0.27 - _desktopColumn / 2),
    panel,
  )!;

  double get _desktopColumn => math.max(_desktopBig, 340);

  double get _desktopTop =>
      (size.height - _desktopBig - 20 - _titleHeight - _controlsHeight) / 2 + 8;

  /// The left edge of the right half on a phone held sideways.
  double get _split => size.width * 0.47;

  Rect get _bigCover {
    switch (mode) {
      case SheetMode.desktop:
        return Rect.fromLTWH(
          _desktopLeft + (_desktopColumn - _desktopBig) / 2,
          _desktopTop,
          _desktopBig,
          _desktopBig,
        );
      case SheetMode.landscape:
        final side = math.min(size.height - top - bottom - 56, _split - 56);
        return Rect.fromLTWH(
          (_split - side) / 2 + 12,
          top + (size.height - top - bottom - side) / 2,
          side,
          side,
        );
      case SheetMode.phone:
        final room = _controlsTop - _titleHeight - top - 44;
        final side = math.max(80.0, math.min(size.width - 56, room - 20));
        return Rect.fromLTWH(
          (size.width - side) / 2,
          top + 40 + (room - side) * 0.5,
          side,
          side,
        );
    }
  }

  Rect get _panelCover => switch (mode) {
    SheetMode.desktop => _bigCover,
    _ => Rect.fromLTWH(24, top + 20, 56, 56),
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

  double get coverRadius => lerpDouble(
    12,
    mode == SheetMode.desktop ? 22 : lerpDouble(26, 13, panel)!,
    _t,
  )!;

  double get _controlsTop => size.height - bottom - _controlsHeight - 12;

  Rect get title {
    switch (mode) {
      case SheetMode.desktop:
        return Rect.fromLTWH(
          _desktopLeft,
          _desktopTop + _desktopBig + 20,
          _desktopColumn,
          _titleHeight,
        );
      case SheetMode.landscape:
        return Rect.lerp(
          Rect.fromLTWH(
            _split + 24,
            _landscapeTop,
            size.width - _split - 56,
            _titleHeight,
          ),
          Rect.fromLTWH(96, top + 18, _split - 96, _titleHeight),
          panel,
        )!;
      case SheetMode.phone:
        return Rect.lerp(
          Rect.fromLTWH(
            28,
            _controlsTop - _titleHeight,
            size.width - 56,
            _titleHeight,
          ),
          Rect.fromLTWH(96, top + 18, size.width - 96 - 20, _titleHeight),
          panel,
        )!;
    }
  }

  double get _landscapeTop =>
      top + (size.height - top - bottom - _titleHeight - _controlsHeight) / 2;

  Rect get controls => switch (mode) {
    SheetMode.desktop => Rect.fromLTWH(
      _desktopLeft,
      _desktopTop + _desktopBig + 20 + _titleHeight,
      _desktopColumn,
      _controlsHeight,
    ),
    SheetMode.landscape => Rect.fromLTWH(
      _split + 24,
      _landscapeTop + _titleHeight,
      size.width - _split - 56,
      _controlsHeight,
    ),
    SheetMode.phone => Rect.fromLTWH(
      28,
      _controlsTop,
      size.width - 56,
      _controlsHeight,
    ),
  };

  Rect get panelArea => switch (mode) {
    SheetMode.desktop => Rect.fromLTRB(
      size.width * 0.54,
      size.height * 0.07,
      size.width - math.max(32, size.width * 0.05),
      size.height * 0.95,
    ),
    SheetMode.landscape => Rect.fromLTRB(
      20,
      top + 84,
      _split,
      size.height - bottom,
    ),
    SheetMode.phone => Rect.fromLTRB(
      20,
      top + 88,
      size.width - 20,
      _controlsTop - 4,
    ),
  };

  double get lyricsSize => switch (mode) {
    SheetMode.desktop => 28,
    SheetMode.landscape => 20,
    SheetMode.phone => 25,
  };
}
