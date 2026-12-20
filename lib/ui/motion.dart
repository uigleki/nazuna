import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// Springs by feel.
/// Ratios below 1 overshoot a little.
abstract final class Springs {
  static final sheet = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 260,
    ratio: 0.88,
  );
  static final swipe = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 300,
    ratio: 0.86,
  );
  static final bouncy = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 320,
    ratio: 0.58,
  );
  static final gentle = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 120,
    ratio: 1,
  );
}

/// A value that a finger can hold and a spring carries on from, always keeping its position and velocity.
class SpringValue extends ChangeNotifier implements ValueListenable<double> {
  SpringValue(
    TickerProvider vsync, {
    double value = 0,
    required this.spring,
    this.tolerance = 0.0005,
  }) : _target = value,
       _controller = AnimationController.unbounded(vsync: vsync, value: value) {
    _controller.addListener(notifyListeners);
  }

  final SpringDescription spring;

  /// How close counts as arrived, in the value's own unit.
  final double tolerance;
  final AnimationController _controller;
  double _target;

  @override
  double get value => _controller.value;
  double get velocity => _controller.velocity;
  double get target => _target;
  bool get isMoving => _controller.isAnimating;

  /// Follows a finger to [value], ending any motion.
  set value(double value) => _controller.value = value;

  /// Stops where it is, as when grabbed.
  void hold() => _controller.stop();

  /// Springs to [target] from here, at the current velocity unless a release gives a new one.
  void to(double target, {double? velocity}) {
    final from = velocity ?? this.velocity;
    _target = target;
    _controller.animateWith(
      SpringSimulation(
        spring,
        value,
        target,
        from,
        snapToEnd: true,
        tolerance: Tolerance(distance: tolerance, velocity: tolerance * 10),
      ),
    );
  }

  /// Moves without spring physics, for reduced motion.
  void fadeTo(double target) {
    _target = target;
    _controller.animateTo(target, duration: const Duration(milliseconds: 160));
  }

  void jump(double target) {
    _target = target;
    _controller.value = target;
  }

  /// Shifts the value without disturbing its motion to [target].
  void shift(double by, {required double target}) {
    final speed = velocity;
    _controller.value = value + by;
    to(target, velocity: speed);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// Resists past the ends of 0..1, the way an overstretched surface does.
double rubber(double x) {
  if (x > 1) return 1 + 0.12 * (1 - math.exp(-(x - 1) * 1.6));
  if (x < 0) return -0.08 * (1 - math.exp(x * 3));
  return x;
}

bool reducedMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);

/// Ticks at a pace of its own while the app is in view, for what moves too little to be worth every frame, each of which draws the whole window again.
class SlowTicker {
  SlowTicker(this._onTick) {
    _lifecycle = AppLifecycleListener(onHide: _sync, onShow: _sync);
  }

  final VoidCallback _onTick;
  late final AppLifecycleListener _lifecycle;
  Duration? _step;
  Timer? _timer;

  /// The time between ticks, or null to stop.
  set step(Duration? value) {
    if (value == _step) return;
    _step = value;
    _sync();
  }

  void _sync() {
    _timer?.cancel();
    final step = _step;
    _timer = step == null || !SchedulerBinding.instance.framesEnabled
        ? null
        : Timer.periodic(step, (_) => _onTick());
  }

  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
  }
}
