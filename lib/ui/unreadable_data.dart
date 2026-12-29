import 'dart:io';

import 'package:drift/isolate.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/platform.dart';
import 'l10n.dart';
import 'messages.dart';

/// Stands in for the app when its data can't be opened, and offers a way on.
class UnreadableData extends StatefulWidget {
  const UnreadableData({
    super.key,
    required this.error,
    required this.isNewer,
    required this.folder,
    required this.setAside,
    required this.restart,
  });

  final Object error;

  /// Whether a later version of the app wrote the data, so that nothing is wrong with it.
  final bool isNewer;

  /// Where the data stays after [setAside].
  final String folder;

  /// Has the next [restart] start without the data.
  final Future<void> Function() setAside;

  /// Puts the app in place of this, or this once more.
  final Future<void> Function() restart;

  @override
  State<UnreadableData> createState() => _UnreadableDataState();
}

class _UnreadableDataState extends State<UnreadableData> {
  /// Pressed again, the button would set the new data aside.
  bool _pressed = false;

  Future<void> _tryAgain() {
    setState(() => _pressed = true);
    return widget.restart();
  }

  Future<void> _startOver() async {
    setState(() => _pressed = true);
    try {
      await widget.setAside();
    } on FileSystemException catch (e) {
      if (!mounted) return;
      setState(() => _pressed = false);
      return showMessage(context, reasonOf(e));
    }
    await widget.restart();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = _cause(widget.error);
    final reason = error is SqliteException ? error.message : '$error';
    final startOver = _pressed ? null : _startOver;
    final startOverText = l10n.startOverText(widget.folder);
    final (text, actions) = switch (error) {
      _ when widget.isNewer => (
        '${l10n.unreadableNewer}\n\n$startOverText',
        [
          TextButton(onPressed: startOver, child: Text(l10n.startOver)),
          FilledButton(
            onPressed: openLatestRelease,
            child: Text(l10n.openDownloadPage),
          ),
        ],
      ),
      SqliteException(:final resultCode) when _passing.contains(resultCode) => (
        l10n.unreadableForNow(reason),
        [
          FilledButton(
            onPressed: _pressed ? null : _tryAgain,
            child: Text(l10n.tryAgain),
          ),
        ],
      ),
      _ => (
        '${l10n.unreadableDamaged(reason)}\n\n$startOverText',
        [FilledButton(onPressed: startOver, child: Text(l10n.startOver))],
      ),
    };
    return Scaffold(
      body: AlertDialog(
        title: Text(l10n.unreadableTitle),
        content: Text(text),
        scrollable: true,
        constraints: const BoxConstraints(maxWidth: 480),
        actions: actions,
      ),
    );
  }
}

/// SQLite's codes for what is wrong around the data and not with it, such as a full disk.
const _passing = {
  5, // SQLITE_BUSY
  8, // SQLITE_READONLY
  10, // SQLITE_IOERR
  13, // SQLITE_FULL
  14, // SQLITE_CANTOPEN
};

Object _cause(Object error) =>
    error is DriftRemoteException ? _cause(error.remoteCause) : error;
