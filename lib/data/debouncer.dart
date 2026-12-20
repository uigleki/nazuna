import 'dart:async';

/// Runs [action] once things have been quiet for [delay].
class Debouncer {
  Debouncer(this.delay, this.action);

  final Duration delay;
  final Future<void> Function() action;
  Timer? _timer;

  void call() {
    _timer?.cancel();
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(action());
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  /// Runs a pending action now.
  Future<void> flush() async {
    if (_timer == null) return;
    _timer!.cancel();
    _timer = null;
    await action();
  }
}
