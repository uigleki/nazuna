import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../drag_handle.dart';
import '../l10n.dart';
import 'settings_tiles.dart';

/// Which sections the library shows, and in what order.
class HomeSettings extends StatelessWidget {
  const HomeSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    final l10n = context.l10n;
    return SettingsList(
      children: [
        SettingsHeading(l10n.sections),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: settings.moveSection,
          children: [
            for (final (i, section) in settings.order.indexed)
              ListTile(
                key: ValueKey(section),
                title: Text(section.label(l10n)),
                leading: Checkbox(
                  semanticLabel: section.label(l10n),
                  value: !settings.hidden.contains(section),
                  onChanged: (v) => settings.setHidden(section, !v!),
                ),
                trailing: DragHandle(index: i),
              ),
          ],
        ),
      ],
    );
  }
}
