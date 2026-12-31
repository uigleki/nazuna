import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'debouncer.dart';

/// Where the settings are kept.
abstract interface class SettingsStore {
  Future<Map<String, Object?>> read();
  void set(String key, Object? value);

  /// Completes once every change so far is saved.
  Future<void> get settled;
}

/// Where the system keeps them, as Android does.
class SystemSettings implements SettingsStore {
  final _preferences = SharedPreferencesAsync();
  Future<void> _last = Future.value();

  @override
  Future<void> get settled => _last;

  @override
  Future<Map<String, Object?>> read() => _preferences.getAll();

  @override
  void set(String key, Object? value) {
    final saved = _last.then((_) => _save(key, value));
    _last = saved.catchError((_) {});
  }

  Future<void> _save(String key, Object? value) => switch (value) {
    null => _preferences.remove(key),
    bool() => _preferences.setBool(key, value),
    int() => _preferences.setInt(key, value),
    double() => _preferences.setDouble(key, value),
    String() => _preferences.setString(key, value),
    List<String>() => _preferences.setStringList(key, value),
    _ => throw ArgumentError.value(value, key),
  };
}

/// The file that shared_preferences reads on Linux and Windows.
/// That package writes over it in place, so a power cut can leave it empty, while this replaces it whole.
class SettingsFile implements SettingsStore {
  SettingsFile(this._path);

  final String _path;
  Map<String, Object?> _values = {};
  bool _changed = false;
  late final _debouncer = Debouncer(
    const Duration(milliseconds: 500),
    () => settled,
  );
  Future<void> _last = Future.value();

  @override
  Future<void> get settled {
    _debouncer.cancel();
    return _last = _last.then((_) => _write());
  }

  @override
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

  @override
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
