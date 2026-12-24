import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

const sourcePage = 'github.com/uigleki/nazuna';

enum UpdateState { unchecked, checking, current, available, failed }

/// Whether GitHub has a newer release than the running one.
class Updates extends ChangeNotifier {
  Updates({
    this.running = const String.fromEnvironment('FLUTTER_BUILD_NAME'),
    this._fetch = _fetchLatest,
  });

  final String running;
  final Future<String> Function() _fetch;

  UpdateState _state = UpdateState.unchecked;
  String _latest = '';
  DateTime? _checked;

  UpdateState get state => _state;

  /// The version of the newest release, once one is [UpdateState.available].
  String get latest => _latest;

  /// Checks unless it did within a day, since Android can keep the app running for many.
  Future<void> checkDaily() async {
    final checked = _checked;
    if (checked != null &&
        clock.now().difference(checked) < const Duration(days: 1)) {
      return;
    }
    await check();
  }

  Future<void> check() async {
    if (_state == UpdateState.checking) return;
    _checked = clock.now();
    _set(UpdateState.checking);
    try {
      _latest = await _fetch();
      _set(
        _isNewer(_latest, running)
            ? UpdateState.available
            : UpdateState.current,
      );
    } on Exception catch (e) {
      debugPrint('Could not check for updates: $e');
      _set(UpdateState.failed);
    }
  }

  void _set(UpdateState state) {
    _state = state;
    notifyListeners();
  }
}

bool _isNewer(String version, String than) {
  final a = _parts(version);
  final b = _parts(than);
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

List<int> _parts(String version) {
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(version);
  if (match == null) throw FormatException('Not a version', version);
  return [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
}

Future<String> _fetchLatest() async {
  const timeout = Duration(seconds: 15);
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    return await () async {
      final request = await client.getUrl(
        Uri.https('api.github.com', '/repos/uigleki/nazuna/releases/latest'),
      );
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Status ${response.statusCode}');
      }
      final body = await response.transform(utf8.decoder).join();
      if (jsonDecode(body) case {'tag_name': final String tag}) {
        return tag.replaceFirst('v', '');
      }
      throw const FormatException('No tag in the release');
    }().timeout(timeout);
  } finally {
    client.close(force: true);
  }
}
