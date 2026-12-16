import 'dart:ffi';
import 'dart:io';

import 'package:flutter/widgets.dart';

@Native<Void Function()>(symbol: 'nazuna_request_tick', isLeaf: true)
external void _requestTick();

@Native<Int64 Function()>(symbol: 'nazuna_frame_time', isLeaf: true)
external int _frameTime();

/// Draws in step with the display on Linux, where the engine itself would stay
/// at 60 frames a second. See `linux/runner/frame_pacing.cc`.
class DisplayBinding extends WidgetsFlutterBinding {
  static void ensureInitialized() {
    Platform.isLinux
        ? DisplayBinding()
        : WidgetsFlutterBinding.ensureInitialized();
  }

  Duration _last = Duration.zero;
  bool _waiting = false;
  bool _resized = false;

  @override
  void scheduleFrame() {
    _requestTick();
    super.scheduleFrame();
  }

  @override
  void handleMetricsChanged() {
    // GTK stands still until the frame of the new size is there.
    _resized = true;
    super.handleMetricsChanged();
  }

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    if (rawTimeStamp == null) return super.handleBeginFrame(null);
    final time = _frameTime();
    if (time < 0 && !_resized) {
      _waiting = true;
      _requestTick();
      platformDispatcher.scheduleFrame();
      return;
    }
    _resized = false;
    final now = time > 0 ? Duration(microseconds: time) : rawTimeStamp;
    // The engine's clock and the display's aren't aligned.
    if (now > _last) _last = now;
    super.handleBeginFrame(_last);
  }

  @override
  void handleDrawFrame() {
    if (_waiting) {
      _waiting = false;
      return;
    }
    super.handleDrawFrame();
  }
}
