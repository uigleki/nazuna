import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/backup.dart';
import '../../data/settings.dart';
import '../../platform/platform.dart';
import '../l10n.dart';
import '../song_actions.dart';
import 'settings_tiles.dart';

/// The language, the look, and backups.
class GeneralSettings extends StatelessWidget {
  const GeneralSettings({super.key});

  Future<void> _saveBackup(BuildContext context) async {
    final platform = context.read<AppPlatform>();
    final backup = context.read<Backup>();
    final l10n = context.l10n;
    // The window may switch its layout while the dialog is open, and unmount [context]
    final root = Navigator.of(context, rootNavigator: true).context;
    final bool saved;
    try {
      saved = await platform.saveBackup(l10n.saveBackup, await backup.write());
    } on Exception catch (error) {
      if (root.mounted) {
        showMessage(root, l10n.saveBackupFailed(reasonOf(error)));
      }
      return;
    }
    if (saved && root.mounted) showMessage(root, l10n.savedBackup);
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final platform = context.read<AppPlatform>();
    final backup = context.read<Backup>();
    final l10n = context.l10n;
    final root = Navigator.of(context, rootNavigator: true).context;
    final String before;
    try {
      final text = await platform.openBackup(l10n.restoreBackup);
      if (text == null) return;
      before = await backup.write();
      await backup.restore(text);
    } on FormatException {
      if (root.mounted) showMessage(root, l10n.notBackup);
      return;
    } on Exception catch (error) {
      if (root.mounted) {
        showMessage(root, l10n.restoreBackupFailed(reasonOf(error)));
      }
      return;
    }
    if (root.mounted) {
      showUndo(root, l10n.restoredBackup, () => backup.restore(before));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    final l10n = context.l10n;
    return SettingsList(
      children: [
        ChoiceSetting(
          title: l10n.language,
          icon: Icons.language_rounded,
          value: settings.language == null
              ? null
              : languageOf(settings.language!),
          choices: {null: l10n.followSystem, ...languages},
          locales: {for (final tag in languages.keys) tag: localeFromTag(tag)},
          onChanged: (tag) => settings.language = tag,
        ),
        ChoiceSetting(
          title: l10n.theme,
          icon: Icons.brightness_6_rounded,
          value: settings.theme,
          choices: {
            ThemeChoice.system: l10n.followSystem,
            ThemeChoice.light: l10n.themeLight,
            ThemeChoice.dark: l10n.themeDark,
          },
          onChanged: (theme) => settings.theme = theme,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.contrast_rounded),
          title: Text(l10n.pureBlack),
          subtitle: Text(l10n.pureBlackHint),
          value: settings.pureBlack,
          onChanged: settings.theme == ThemeChoice.light
              ? null
              : (v) => settings.pureBlack = v,
        ),
        ChoiceSetting(
          title: l10n.seekBarStyle,
          icon: Icons.linear_scale_rounded,
          value: settings.seekBarStyle,
          choices: {
            SeekBarStyle.plain: l10n.seekBarPlain,
            SeekBarStyle.moodbar: l10n.seekBarMoodbar,
            SeekBarStyle.waveform: l10n.seekBarWaveform,
            SeekBarStyle.coloredWaveform: l10n.seekBarColoredWaveform,
          },
          onChanged: (style) => settings.seekBarStyle = style,
        ),
        SettingsHeading(l10n.backup),
        ListTile(
          leading: const Icon(Icons.save_alt_rounded),
          title: Text(l10n.saveBackup),
          subtitle: Text(l10n.saveBackupHint),
          onTap: () => _saveBackup(context),
        ),
        ListTile(
          leading: const Icon(Icons.settings_backup_restore_rounded),
          title: Text(l10n.restoreBackup),
          subtitle: Text(l10n.restoreBackupHint),
          onTap: () => _restoreBackup(context),
        ),
      ],
    );
  }
}
