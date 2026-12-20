import 'package:tray_manager/tray_manager.dart';

import 'platform.dart';

/// The icon in the tray, with [TrayItem]s as its menu.
class AppTrayIcon {
  AppTrayIcon(List<TrayItem> items, void Function(TrayCommand command) run) {
    for (final item in items) {
      final entry =
          MenuItem.createWithLabelAndType(item.label, MenuItemType.normal)!
            ..isEnabled = item.enabled
            ..addListener((event) {
              if (event is MenuItemClickedEvent) run(item.command);
            });
      _entries.add(entry);
      _menu.addItem(entry);
    }
    _icon
      ..icon = ImageAsset.fromAsset('assets/tray.png')
      ..setTooltip('Nazuna')
      ..setContextMenu(_menu)
      ..setContextMenuTrigger(ContextMenuTrigger.rightClicked)
      ..addListener((event) {
        // GNOME only tells of double clicks
        if (event is TrayIconClickedEvent ||
            event is TrayIconDoubleClickedEvent) {
          run(TrayCommand.show);
        }
      })
      ..setVisible(true);
  }

  final _icon = TrayIcon.create()!;
  final _menu = Menu.create()!;
  final _entries = <MenuItem>[];

  /// Takes the same commands as before, in the same order.
  void update(List<TrayItem> items) {
    for (final (i, item) in items.indexed) {
      _entries[i]
        ..label = item.label
        ..isEnabled = item.enabled;
    }
    // On Linux, the tray only reads the menu again once it is set.
    _icon.setContextMenu(_menu);
  }

  void dispose() {
    _icon.dispose();
    _menu.dispose();
    for (final entry in _entries) {
      entry.dispose();
    }
  }
}
