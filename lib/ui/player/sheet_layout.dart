import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../tokens.dart';

enum SheetMode { phone, landscape, desktop }

/// The player's layout for a window, by Material 3's window size classes: side by side from an expanded width, and side by side within the screen where a phone held sideways is compact in height.
SheetMode sheetModeFor(Size size) {
  if (size.height < compactHeight) {
    return size.width > size.height ? SheetMode.landscape : SheetMode.phone;
  }
  return WindowClass.of(size.width).index >= WindowClass.expanded.index
      ? SheetMode.desktop
      : SheetMode.phone;
}

/// Material 3 Expressive's icon buttons the player is built of: a large play button between narrow large skip buttons, and medium toggles.
abstract final class PlayerButtons {
  static const play = 96.0;
  static const skip = 64.0;
  static const toggle = 56.0;
  static const narrowToggle = 48.0;

  /// The row of shuffle, previous, play, next, and repeat.
  static const row = toggle * 2 + skip * 2 + play;

  /// The row with narrow toggles.
  static const snugRow = narrowToggle * 2 + skip * 2 + play;

  /// The row a size smaller, with a play button of 56 between narrow buttons.
  static const leastRow = narrowToggle * 4 + 56;
}

/// Where everything on the player sits, as a pure function of its size, how far it is open, and which page it shows.
class SheetLayout {
  /// Takes the window of [context], without what the keyboard covers of it, which would change on every frame as that slides in.
  factory SheetLayout.of(
    BuildContext context, {
    required double open,
    required double page,
  }) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.viewPaddingOf(context);
    return SheetLayout._(
      size: size,
      top: padding.top,
      bottom: padding.bottom,
      open: open,
      page: page,
      textScaler: MediaQuery.textScalerOf(context)
          .clamp(maxScaleFactor: largestText(size)),
    );
  }

  SheetLayout._({
    required this.size,
    required this.top,
    required this.bottom,
    required this.open,
    required this.page,
    required this.textScaler,
  }) : mode = sheetModeFor(size);

  final Size size;

  /// Space taken by system bars.
  final double top;
  final double bottom;

  /// 0 for the mini player, 1 for the full one.
  /// Slightly outside while a finger overstretches it.
  final double open;

  /// The page a phone shows: the queue at -1, the cover at 0, and the lyrics at 1.
  final double page;
  final SheetMode mode;

  /// How large the text is, up to [largestText].
  final TextScaler textScaler;

  /// How far the text grows with the system's, as in Material's own bars: beyond this the controls have no room beside it.
  /// A window as short as a phone on its side has none to spare.
  static double largestText(Size size) => size.height < 520 ? 1 : 1.3;

  double _line(double size, double height) =>
      (textScaler.scale(size) * height / size).ceilToDouble();

  /// The phone's mini player: a small top app bar's height.
  static const miniHeight = Sizes.bar;

  /// The desktop's player bar: rows of compact controls and of the seek bar, each a dense target high.
  static const _desktopMiniHeight = Space.s * 2 + denseTarget * 2;

  /// Material's least target, made dense as it is for a pointer.
  static const denseTarget = Sizes.target - Space.s;

  static const margin = Space.s;

  static double _miniOf(SheetMode mode) =>
      mode == SheetMode.desktop ? _desktopMiniHeight : miniHeight;

  /// Space to leave free for the mini player under other content.
  static double inset(Size size, double bottom) =>
      _miniOf(sheetModeFor(size)) + margin * 2 + bottom;

  double get _t => open.clamp(0.0, 1.0);

  double _mix(double a, double b) => a + (b - a) * open;

  /// The distance a finger covers between closed and open.
  double get travel => size.height - mini - margin - bottom;

  Rect get sheet {
    final width = _mix(size.width - margin * 2, size.width);
    return Rect.fromLTWH(
      (size.width - width) / 2,
      _mix(travel, 0),
      width,
      math.max(mini, _mix(mini, size.height)),
    );
  }

  /// The mini player's height.
  double get mini => _miniOf(mode);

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
    final side = mini == miniHeight ? mini - Space.s * 2 : Sizes.listImage;
    final inset = (mini - side) / 2;
    return Rect.fromLTWH(inset, inset, side, side);
  }

  /// The mini player's text starts after its cover.
  double get miniText => _miniCover.right + Space.l;

  /// The seek bar with its times in the type of [_timeLine].
  double get _seekHeight => Sizes.target + _timeLine;

  /// The seek bar and the row of large buttons.
  double get _controlsHeight => _seekHeight + Space.s + PlayerButtons.play;

  /// A line of Material 3's small body type, which the times are in.
  double get _timeLine => _line(12, 16);

  /// The song's title and artist, in the type of [FullTitle].
  double get _titleHeight => _line(22, 28) + _line(16, 24) + Space.s;

  /// The close button along the top.
  static const _bar = Sizes.target + Space.s;

  /// How far a phone's page is from the cover, which decides between the large controls and the compact ones.
  double get away => mode == SheetMode.phone ? page.abs().clamp(0.0, 1.0) : 0;

  /// The large controls are gone before the compact ones appear in their place.
  double get largeOpacity => (1 - away * 2).clamp(0.0, 1.0);
  double get compactOpacity => (away * 2 - 1).clamp(0.0, 1.0);

  // --- On a phone ----------------------------------------------------------

  /// What comes next, along the bottom under the large controls.
  Rect get next => Rect.fromLTRB(
    0,
    size.height - bottom - Sizes.bar,
    size.width,
    size.height,
  );

  double get _largeTop => next.top - Space.l - _controlsHeight;

  /// The mini player's row, where it is while closed, under the queue and the lyrics.
  Rect get compact => Rect.fromLTWH(margin, travel, miniWidth, miniHeight);

  double get _compactTop => compact.top - _seekHeight;

  Rect get _smallCover => _miniCover.shift(compact.topLeft);

  // --- Side by side --------------------------------------------------------

  double get _height => size.height - top - bottom;

  double get _panes => size.width - _edge * 2 - Space.xl;

  /// The smaller pane, of cover and controls.
  double get _left =>
      math.max(_panes * 0.4, math.min(PlayerButtons.row, _panes / 2));

  double get _sideCover => switch (mode) {
    // The title needs all of a pane this narrow, as in a split screen
    SheetMode.landscape when _left < 240 => 0,
    SheetMode.landscape => math.max(
      Sizes.listImage,
      math.min(_left / 4, _height - _bar - Space.s * 2 - _controlsHeight),
    ),
    _ => math.max(
      Sizes.listImage,
      math.min(
        _left,
        _height - _bar * 2 - Space.l - _titleHeight - _controlsHeight,
      ),
    ),
  };

  /// The width of the title and controls in the left pane.
  double get _column => mode == SheetMode.landscape
      ? _left
      : math.max(_sideCover, PlayerButtons.row);

  double get _columnLeft => _edge + (_left - _column) / 2;

  /// The cover and the title, down to the controls.
  double get _headHeight => switch (mode) {
    SheetMode.landscape => math.max(_sideCover, _titleHeight) + Space.s,
    _ => _sideCover + Space.l + _titleHeight,
  };

  double get _columnTop =>
      top + math.max(_bar, (_height - _headHeight - _controlsHeight) / 2);

  double get _titleMiddle =>
      _columnTop + math.max(_sideCover, _titleHeight) / 2;

  double get _sideControlsTop => _columnTop + _headHeight;

  /// The choice between the queue and the lyrics, over them.
  Rect get header => Rect.fromLTWH(
    _edge + _left + Space.xl,
    top + (mode == SheetMode.landscape ? Space.s : _edge),
    _panes - _left,
    Sizes.target,
  );

  // --- Everywhere ----------------------------------------------------------

  Rect get _bigCover {
    switch (mode) {
      case SheetMode.desktop:
        return Rect.fromLTWH(
          _columnLeft + (_column - _sideCover) / 2,
          _columnTop,
          _sideCover,
          _sideCover,
        );
      case SheetMode.landscape:
        return Rect.fromLTWH(_columnLeft, _columnTop, _sideCover, _sideCover);
      case SheetMode.phone:
        final above = top + _bar;
        final room = _largeTop - _titleHeight - Space.l - above;
        final side = math.max(
          Sizes.listImage,
          math.min(size.width - _edge * 2, room),
        );
        return Rect.fromLTWH(
          (size.width - side) / 2 - page * size.width,
          above + (room - side) / 2,
          side,
          side,
        );
    }
  }

  Rect _opening(Rect full) => Rect.lerp(_miniCover, full, open)!;

  /// The cover, which leaves with its page and is the small one on the others.
  Rect get cover => _opening(away < 1 ? _bigCover : _smallCover);

  /// The small cover, while the large one is still leaving.
  Rect? get secondCover => away > 0 && away < 1 ? _opening(_smallCover) : null;

  /// Concentric with the mini player, and as round as a large surface when open, or as a list's image where it is as small as one.
  double coverRadius({bool small = false}) => lerpDouble(
    Corner.large - Space.s,
    small || mode == SheetMode.landscape || away == 1
        ? Corner.small
        : Corner.extraLarge,
    _t,
  )!;

  Rect get title => switch (mode) {
    SheetMode.desktop => Rect.fromLTWH(
      _columnLeft,
      _bigCover.bottom + Space.l,
      _column,
      _titleHeight,
    ),
    SheetMode.landscape => Rect.fromLTRB(
      _sideCover == 0 ? _columnLeft : _bigCover.right + Space.l,
      _titleMiddle - _titleHeight / 2,
      _columnLeft + _column,
      _titleMiddle + _titleHeight / 2,
    ),
    SheetMode.phone => Rect.fromLTWH(
      _edge - page * size.width,
      _largeTop - _titleHeight - Space.l,
      size.width - _edge * 2,
      _titleHeight,
    ),
  };

  /// The seek bar, which moves between the large controls and the compact ones.
  Rect get seek => switch (mode) {
    SheetMode.phone => Rect.fromLTWH(
      _edge,
      lerpDouble(_largeTop, _compactTop, away)!,
      size.width - _edge * 2,
      _seekHeight,
    ),
    _ => Rect.fromLTWH(_columnLeft, _sideControlsTop, _column, _seekHeight),
  };

  /// The margins of a message, above the system bars, that keep it off the controls.
  EdgeInsets get message {
    final closed = _t < 0.5;
    if (mode == SheetMode.phone || closed && mode == SheetMode.landscape) {
      final under = closed
          ? travel
          : away < 0.5
          ? size.height - bottom
          : _compactTop;
      return EdgeInsets.fromLTRB(
        Space.l,
        0,
        Space.l,
        size.height - bottom - under + Space.s,
      );
    }
    final beside = closed ? 0.0 : header.left;
    final room = size.width - beside - (closed ? 0 : _edge);
    final width = math.min(_messageWidth, room);
    final left = beside + (room - width) / 2;
    return EdgeInsets.fromLTRB(
      left,
      0,
      size.width - left - width,
      (closed ? size.height - bottom - travel : 0) + Space.s,
    );
  }

  /// Material 3's narrowest snack bar on the desktop.
  static const _messageWidth = 344.0;

  Rect get transport {
    final phone = mode == SheetMode.phone;
    return Rect.fromLTWH(
      phone ? _edge : _columnLeft,
      (phone ? _largeTop : _sideControlsTop) + _seekHeight + Space.s,
      phone ? size.width - _edge * 2 : _column,
      PlayerButtons.play,
    );
  }

  /// Where the queue at -1 and the lyrics at 1 are, which share one place beside the cover.
  Rect panel(double at) => switch (mode) {
    SheetMode.phone => Rect.fromLTRB(
      _edge,
      top + _bar,
      size.width - _edge,
      _compactTop,
    ).translate((at - page) * size.width, 0),
    _ => Rect.fromLTRB(
      header.left,
      header.bottom + Space.s,
      header.right,
      size.height - bottom - (mode == SheetMode.desktop ? _edge : 0),
    ),
  };
}

bool isDesktop(BuildContext context) =>
    sheetModeFor(MediaQuery.sizeOf(context)) == SheetMode.desktop;
