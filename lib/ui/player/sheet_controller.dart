import 'package:material_ui/material_ui.dart';

import '../../data/settings.dart';
import '../motion.dart';

/// Where a page of a phone's player is, from the queue on the left to the lyrics on the right.
extension PagePlace on PlayerPage {
  double get place => index - 1.0;
}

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

  /// How far the sheet was open as the back gesture began, which may have caught it on its way.
  double _peekFrom = 1;

  void startPeek() {
    open.hold();
    _peekFrom = open.value;
  }

  /// Follows Android's back gesture, which runs from 0 to 1.
  void peekBack(double progress) =>
      open.value = _peekFrom * (1 - 0.42 * Curves.easeOut.transform(progress));

  @override
  void dispose() {
    open.dispose();
    super.dispose();
  }
}
