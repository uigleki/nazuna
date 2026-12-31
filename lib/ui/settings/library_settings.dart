import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../../data/stats.dart';
import '../../library/library.dart';
import '../../platform/platform.dart';
import '../l10n.dart';
import '../messages.dart';
import '../page_opener.dart';
import 'folder_tree.dart';
import 'settings_tiles.dart';

/// Which songs there are.
class LibrarySettings extends StatelessWidget {
  const LibrarySettings({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    final library = context.watch<Library>();
    final platform = context.read<AppPlatform>();
    final stats = context.read<PlayStats>();
    final l10n = context.l10n;
    return SettingsList(
      children: [
        if (platform is DesktopPlatform) ...[
          SettingsHeading(l10n.musicFolders),
          for (final folder in platform.folders)
            ListTile(
              leading: const Icon(Icons.folder_rounded),
              title: Text(folder),
              // Without any folder, the default one is used again
              trailing:
                  platform.folders.length == 1 &&
                      folder == platform.defaultFolder
                  ? null
                  : IconButton(
                      tooltip: l10n.remove,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        final before = settings.folders;
                        final rest = [
                          for (final f in platform.folders)
                            if (f != folder) f,
                        ];
                        settings.setFolders(rest.isEmpty ? null : rest);
                        showUndo(
                          context,
                          l10n.removedFolder(folder),
                          () => settings.setFolders(before),
                        );
                      },
                    ),
            ),
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: Text(l10n.addFolder),
            onTap: () => platform.addFolder(l10n.addFolder),
          ),
        ],
        if (platform is AndroidPlatform)
          ListTile(
            leading: const Icon(Icons.folder_rounded),
            title: Text(l10n.musicFolders),
            subtitle: Text(l10n.musicFoldersHint),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => PageOpener.of(context)(
              SettingsScaffold(
                title: l10n.musicFolders,
                body: ListenableBuilder(
                  listenable: Listenable.merge([settings, library]),
                  builder: (_, _) => SettingsList(
                    children: [
                      FolderTree(
                        folders: platform.foundFolders,
                        settings: settings,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (platform is DesktopPlatform) SettingsHeading(l10n.songs),
        SliderSetting(
          title: l10n.hideShort,
          icon: Icons.timer_off_outlined,
          value: settings.shortest.toDouble(),
          min: 0,
          max: longestShortest.toDouble(),
          divisions: longestShortest,
          label: (v) => v == 0 ? l10n.off : l10n.shorterThan(v.round()),
          onChanged: (v) => settings.shortest = v.round(),
        ),
        ListTile(
          leading: const Icon(Icons.refresh_rounded),
          title: Text(l10n.rescan),
          subtitle: Text(
            library.scanning
                ? l10n.scanning
                : l10n.songCount(library.songs.length),
          ),
          onTap: library.scanning ? null : library.scanNow,
        ),
        ListTile(
          leading: const Icon(Icons.history_toggle_off_rounded),
          title: Text(l10n.forgetHistory),
          subtitle: Text(l10n.forgetHistoryHint),
          onTap: () async {
            void failed(Object _) {
              if (context.mounted) showMessage(context, l10n.notSaved);
            }

            try {
              final undo = await stats.forget();
              if (!context.mounted) return;
              showUndo(
                context,
                l10n.clearedHistory,
                () => undo().catchError(failed),
              );
            } on Object catch (e) {
              failed(e);
            }
          },
        ),
      ],
    );
  }
}
