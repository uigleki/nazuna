import 'dart:io';

import 'package:drift/isolate.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/platform.dart';
import 'l10n.dart';
import 'messages.dart';

/// Stands in for the app when its data can't be opened, and offers to go on without it.
class UnreadableData extends StatefulWidget {
  const UnreadableData({
    super.key,
    required this.error,
    required this.isNewer,
    required this.folder,
    required this.startOver,
  });

  final Object error;

  /// Whether a later version of the app wrote the data, so that nothing is wrong with it.
  final bool isNewer;

  /// Where the data stays after [startOver].
  final String folder;
  final Future<void> Function() startOver;

  @override
  State<UnreadableData> createState() => _UnreadableDataState();
}

class _UnreadableDataState extends State<UnreadableData> {
  bool _startingOver = false;

  Future<void> _startOver() async {
    // Pressed again, it would rename the new data
    setState(() => _startingOver = true);
    try {
      await widget.startOver();
    } on FileSystemException catch (e) {
      if (!mounted) return;
      setState(() => _startingOver = false);
      showMessage(context, reasonOf(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cause = widget.isNewer
        ? l10n.unreadableNewer
        : l10n.unreadableDamaged(_reason(widget.error));
    final startOver = _startingOver ? null : _startOver;
    return Scaffold(
      body: AlertDialog(
        title: Text(l10n.unreadableTitle),
        content: Text('$cause\n\n${l10n.startOverText(widget.folder)}'),
        scrollable: true,
        constraints: const BoxConstraints(maxWidth: 480),
        actions: widget.isNewer
            ? [
                TextButton(onPressed: startOver, child: Text(l10n.startOver)),
                FilledButton(
                  onPressed: openLatestRelease,
                  child: Text(l10n.openDownloadPage),
                ),
              ]
            : [FilledButton(onPressed: startOver, child: Text(l10n.startOver))],
      ),
    );
  }
}

/// In SQLite's words, without the statement that ran into it.
String _reason(Object error) => switch (error) {
  DriftRemoteException(:final remoteCause) => _reason(remoteCause),
  SqliteException(:final message) => message,
  _ => '$error',
};
