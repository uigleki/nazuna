import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../data/settings.dart';
import 'l10n.dart';
import 'tokens.dart';

/// Where Android mounts its storage volumes.
final _volume = RegExp(r'^/storage/(emulated/\d+|(?!emulated\b)[^/]+)');

String _volumeName(String volume, AppLocalizations l10n) =>
    volume.startsWith('emulated/') ? l10n.internalStorage : l10n.sdCard(volume);

/// [path] without the start that nearly every folder on the device shares.
String shortPath(String path, AppLocalizations l10n) {
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      final volume = _volume.firstMatch(path);
      if (volume == null) return path;
      final inside = p.relative(path, from: volume[0]);
      final name = _volumeName(volume[1]!, l10n);
      if (inside == '.') return name;
      return volume[1]!.startsWith('emulated/') ? inside : p.join(name, inside);
    case TargetPlatform.linux:
      final home = Platform.environment['HOME'];
      if (home == null) return path;
      if (path == home) return '~';
      return p.isWithin(home, path)
          ? p.join('~', p.relative(path, from: home))
          : path;
    default:
      return path;
  }
}

class _Folder {
  _Folder(this.path, this.name, {this.volume});

  final String path;
  final String name;

  /// The storage volume a root folder stands for, as Android names it.
  final String? volume;
  final children = <String, _Folder>{};

  /// Songs directly inside.
  int own = 0;

  late final int songs = children.values.fold(own, (sum, c) => sum + c.songs);

  /// Null when only part of it is included, counting what may be added later.
  bool? included(Settings settings) {
    final states = {
      settings.includesFolder(path),
      for (final child in children.values) child.included(settings),
    };
    return states.length == 1 ? states.single : null;
  }

  /// Takes on the state of its folders once they all agree.
  void settle(Settings settings) {
    final states = {
      if (own > 0) settings.includesFolder(path),
      for (final child in children.values) child.included(settings),
    };
    final value = states.length == 1 ? states.single : null;
    if (value != null && settings.includesFolder(path) != value) {
      settings.setFolderIncluded(path, value);
    }
  }
}

/// The folders that hold music, to choose which ones the library takes in.
class FolderTree extends StatefulWidget {
  const FolderTree({
    super.key,
    required this.folders,
    required this.settings,
    required this.onChanged,
  });

  /// How many songs each folder holds directly.
  final Map<String, int> folders;
  final Settings settings;
  final VoidCallback onChanged;

  @override
  State<FolderTree> createState() => _FolderTreeState();
}

class _FolderTreeState extends State<FolderTree> {
  final _open = <String>{};
  late List<_Folder> _roots = _build();

  @override
  void didUpdateWidget(FolderTree oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.folders, widget.folders)) _roots = _build();
  }

  List<_Folder> _build() {
    final roots = <String, _Folder>{};
    for (final MapEntry(key: path, value: songs) in widget.folders.entries) {
      final volume = _volume.firstMatch(path);
      final root = volume?[0] ?? '/';
      var folder = roots[root] ??= _Folder(root, root, volume: volume?[1]);
      if (path != root) {
        for (final name in p.split(p.relative(path, from: root))) {
          final parent = folder;
          folder = parent.children[name] ??= _Folder(
            p.join(parent.path, name),
            name,
          );
        }
      }
      folder.own = songs;
    }
    bool internal(_Folder f) => f.volume?.startsWith('emulated/') ?? false;
    final out = roots.values.toList()
      ..sort(
        (a, b) => internal(a) != internal(b)
            ? (internal(a) ? -1 : 1)
            : a.path.compareTo(b.path),
      );
    if (out.length == 1) _open.add(out.single.path);
    return out;
  }

  static int _byName(_Folder a, _Folder b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());

  void _toggleOpen(_Folder folder) => setState(() {
    if (_open.remove(folder.path)) return;
    // A folder with a single way in is not worth a tap of its own.
    for (var at = folder; ; at = at.children.values.single) {
      _open.add(at.path);
      if (at.own > 0 || at.children.length != 1) break;
    }
  });

  Iterable<Widget> _rows(_Folder folder, List<_Folder> parents) sync* {
    final l10n = context.l10n;
    final name = switch (folder.volume) {
      null => folder.name,
      final volume => _volumeName(volume, l10n),
    };
    final included = folder.included(widget.settings);
    final open = _open.contains(folder.path);
    final leaf = folder.children.isEmpty;
    void toggle() {
      widget.settings.setFolderIncluded(folder.path, included != true);
      for (final parent in parents.reversed) {
        parent.settle(widget.settings);
      }
      widget.onChanged();
    }

    yield ListTile(
      key: ValueKey(folder.path),
      // Each level in by the width of the chevron that opens it.
      contentPadding: EdgeInsetsDirectional.only(
        start: Space.l + Sizes.icon * parents.length,
        end: Space.xl,
      ),
      horizontalTitleGap: Space.s,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: Sizes.icon,
            child: leaf
                ? null
                : AnimatedRotation(
                    turns: open ? 0.25 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: const Icon(Icons.chevron_right_rounded),
                  ),
          ),
          Checkbox(
            tristate: true,
            value: included,
            semanticLabel: name,
            onChanged: (_) => toggle(),
          ),
        ],
      ),
      title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Text('${folder.songs}'),
      onTap: leaf ? toggle : () => _toggleOpen(folder),
    );
    if (!open) return;
    for (final child in folder.children.values.toList()..sort(_byName)) {
      yield* _rows(child, [...parents, folder]);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(children: [for (final root in _roots) ..._rows(root, const [])]);
}
