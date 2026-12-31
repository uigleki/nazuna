import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'debouncer.dart';

/// The file that shared_preferences reads on Linux and Windows.
/// That package writes over it in place, so a power cut can leave it empty, while this replaces it whole.
class SettingsFile {
  SettingsFile(this._path);

  final String _path;
  Map<String, Object?> _values = {};
  bool _changed = false;
  late final _debouncer = Debouncer(
    const Duration(milliseconds: 500),
    () => settled,
  );
  Future<void> _last = Future.value();

  /// Completes once every change so far is saved.
  Future<void> get settled {
    _debouncer.cancel();
    return _last = _last.then((_) => _write());
  }

  Future<Map<String, Object?>> read() async {
    final file = File(_path);
    if (await file.exists()) {
      try {
        final json = jsonDecode(utf8.decode(await file.readAsBytes()));
        if (json is! Map<String, Object?>) {
          throw const FormatException('Not a map');
        }
        _values = json;
      } on FormatException catch (e) {
        debugPrint('Could not read the settings: $e');
        await file.rename('$_path.damaged');
      }
    }
    return {..._values};
  }

  void set(String key, Object? value) {
    value == null ? _values.remove(key) : _values[key] = value;
    _changed = true;
    _debouncer();
  }

  Future<void> _write() async {
    if (!_changed) return;
    _changed = false;
    try {
      final part = File('$_path.part');
      await part.writeAsString(jsonEncode(_values), flush: true);
      await part.rename(_path);
    } on FileSystemException catch (e) {
      debugPrint('Could not save the settings: $e');
      _changed = true;
    }
  }
}
