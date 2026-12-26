import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/settings.dart';
import '../../data/updates.dart';
import '../l10n.dart';
import '../song_actions.dart';
import 'settings_tiles.dart';

/// The app itself.
class AboutSettings extends StatelessWidget {
  const AboutSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = context.watch<Settings>();
    final updates = context.watch<Updates>();
    final version = l10n.version(updates.running);
    return SettingsList(
      children: [
        ListTile(
          leading: const Icon(Icons.music_note_rounded),
          title: const Text('Nazuna'),
          subtitle: Text(version),
        ),
        if (updates.state == UpdateState.available)
          Builder(
            builder: (context) => ListTile(
              leading: const Icon(Icons.system_update_alt_rounded),
              title: Text(l10n.updateAvailable(updates.latest)),
              subtitle: Text(l10n.openDownloadPage),
              trailing: const Icon(Icons.open_in_new_rounded),
              selected: true,
              selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
              selectedTileColor: Theme.of(context)
                  .colorScheme
                  .secondaryContainer,
              onTap: openLatestRelease,
            ),
          )
        else
          ListTile(
            leading: const Icon(Icons.system_update_alt_rounded),
            title: Text(l10n.checkForUpdates),
            subtitle: switch (updates.state) {
              UpdateState.checking => Text(l10n.checking),
              UpdateState.current => Text(l10n.upToDate),
              UpdateState.failed => Text(l10n.couldNotCheck),
              _ => null,
            },
            onTap: updates.check,
          ),
        SwitchListTile(
          secondary: const Icon(Icons.update_rounded),
          title: Text(l10n.checkAutomatically),
          subtitle: Text(l10n.checkAutomaticallyHint),
          value: settings.checkForUpdates,
          onChanged: (v) => settings.checkForUpdates = v,
        ),
        ListTile(
          leading: const Icon(Icons.code_rounded),
          title: Text(l10n.sourceCode),
          subtitle: const Text(sourcePage),
          trailing: const Icon(Icons.open_in_new_rounded),
          onTap: () => launchUrl(Uri.parse('https://$sourcePage')),
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: Text(l10n.licenses),
          subtitle: Text(l10n.licensesHint),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => showLicensePage(
            context: context,
            applicationName: 'Nazuna',
            applicationVersion: version,
          ),
        ),
      ],
    );
  }
}
