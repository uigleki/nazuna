import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

/// Where the app keeps its own files.
/// Music files are never written.
class AppDirs {
  const AppDirs({required this.data, required this.cache});

  factory AppDirs.linux(Map<String, String> env) {
    String base(String variable, String fallback) {
      final value = env[variable];
      return value != null && p.isAbsolute(value)
          ? value
          : p.join(env['HOME']!, fallback);
    }

    return AppDirs(
      data: p.join(base('XDG_DATA_HOME', '.local/share'), 'nazuna'),
      cache: p.join(base('XDG_CACHE_HOME', '.cache'), 'nazuna'),
    );
  }

  final String data;
  final String cache;
}

/// One JSON file, replaced atomically.
class JsonFile {
  JsonFile(this.path);

  final String path;
  Future<void> _last = Future.value();

  /// Completes once every write so far is on disk.
  Future<void> get settled => _last;

  Future<Object?> read() async {
    try {
      final text = await File(path).readAsString();
      return text.length < 100000
          ? jsonDecode(text)
          : await Isolate.run(() => jsonDecode(text));
    } on FileSystemException {
      return null;
    } on FormatException {
      // Set it aside instead of overwriting data someone may want to recover.
      await File(path).rename('$path.damaged');
      return null;
    }
  }

  Future<void> write(Object? value) {
    final next = _last.then((_) async {
      await Directory(p.dirname(path)).create(recursive: true);
      final temporary = File('$path.new');
      await temporary.writeAsString(jsonEncode(value), flush: true);
      await _replace(temporary);
    });
    _last = next.catchError((_) {});
    return next;
  }

  /// Windows refuses while another program, such as a virus scanner, has the old file open.
  Future<void> _replace(File temporary) async {
    final clock = Stopwatch()..start();
    while (true) {
      try {
        await temporary.rename(path);
        return;
      } on FileSystemException {
        if (!Platform.isWindows || clock.elapsed > const Duration(seconds: 2)) {
          rethrow;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  }
}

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
