import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../l10n.dart';
import 'settings_tiles.dart';

/// What the desktop shows of the app.
class WindowSettings extends StatelessWidget {
  const WindowSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    final l10n = context.l10n;
    return SettingsList(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.web_asset_rounded),
          title: Text(l10n.trayIcon),
          value: settings.trayIcon,
          onChanged: (v) => settings.trayIcon = v,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.move_to_inbox_rounded),
          title: Text(l10n.closeToTray),
          value: settings.closeToTray,
          onChanged: settings.trayIcon ? (v) => settings.closeToTray = v : null,
        ),
      ],
    );
  }
}
