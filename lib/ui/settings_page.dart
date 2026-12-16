import 'package:material_ui/material_ui.dart';

import '../platform/platform.dart';
import 'app_scope.dart';
import 'pages.dart';
import 'song_actions.dart';

const shortcutHelp = [
  ('Space', 'Play or pause'),
  ('← →', 'Seek 5 seconds'),
  ('Ctrl ← →', 'Previous or next song'),
  ('Ctrl ↑ ↓', 'Volume'),
  ('M', 'Mute'),
  ('S', 'Shuffle'),
  ('R', 'Repeat'),
  ('F', 'Favorite the current song'),
  ('P', 'Open or close the player'),
  ('L', 'Lyrics'),
  ('Q', 'Queue'),
  ('Ctrl F', 'Search'),
  ('Ctrl 1 – 5', 'Go to a section'),
  ('Esc', 'Back'),
];

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final settings = app.settings;
    final platform = app.platform;
    final colors = Theme.of(context).colorScheme;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      child: Text(
        text,
        style: TextStyle(color: colors.primary, fontWeight: FontWeight.w600),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([settings, app.library]),
        builder: (context, _) => Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: EdgeInsets.only(bottom: bottomInset(context)),
              children: [
                heading('Sections'),
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  onReorderItem: settings.moveSection,
                  children: [
                    for (final (i, section) in settings.order.indexed)
                      ListTile(
                        key: ValueKey(section),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 24,
                        ),
                        title: Text(section.label),
                        leading: Checkbox(
                          value: !settings.hidden.contains(section),
                          onChanged: (v) => settings.setHidden(section, !v!),
                        ),
                        trailing: ReorderableDragStartListener(
                          index: i,
                          child: const Icon(
                            Icons.drag_handle_rounded,
                            semanticLabel: 'Reorder',
                          ),
                        ),
                      ),
                  ],
                ),
                heading('Library'),
                if (platform is LinuxPlatform) ...[
                  for (final folder in platform.folders)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      leading: const Icon(Icons.folder_rounded),
                      title: Text(folder),
                      trailing: IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          final before = settings.folders;
                          final rest = [
                            for (final f in platform.folders)
                              if (f != folder) f,
                          ];
                          settings.setFolders(rest.isEmpty ? null : rest);
                          app.library.rescanSoon();
                          showUndo(context, 'Removed $folder', () {
                            settings.setFolders(before);
                            app.library.rescanSoon();
                          });
                        },
                      ),
                    ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: const Icon(Icons.add_rounded),
                    title: const Text('Add a folder'),
                    onTap: () async {
                      final folder = await platform.pickFolder();
                      if (folder == null || platform.folders.contains(folder)) {
                        return;
                      }
                      settings.setFolders([...platform.folders, folder]);
                      app.library.rescanSoon();
                    },
                  ),
                ],
                if (platform is AndroidPlatform) ...[
                  for (final folder in {
                    ...platform.foundFolders,
                    ...settings.excluded,
                  }.toList()..sort())
                    CheckboxListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      secondary: const Icon(Icons.folder_rounded),
                      title: Text(folder),
                      value: !settings.excluded.contains(folder),
                      onChanged: (v) {
                        settings.setExcluded(folder, !v!);
                        app.library.rescanSoon();
                      },
                    ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: const Icon(Icons.lyrics_outlined),
                    title: const Text('Lyrics files'),
                    subtitle: Text(
                      settings.lyricsTree == null
                          ? 'Choose your music folder to show the .lrc files '
                                'in it. Embedded lyrics need nothing.'
                          : 'Reading .lrc files from the folder you chose',
                    ),
                    onTap: () async {
                      final tree = await platform.pickLyricsFolder();
                      if (tree != null) settings.lyricsTree = tree;
                    },
                  ),
                ],
                if (platform is LinuxPlatform) ...[
                  heading('Window'),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: const Text('Quit when the window closes'),
                    subtitle: const Text(
                      'Otherwise music keeps playing without a window',
                    ),
                    value: settings.quitOnClose,
                    onChanged: (v) => settings.quitOnClose = v,
                  ),
                  heading('Keyboard'),
                  for (final (keys, action) in shortcutHelp)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 5,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 120,
                            child: Text(
                              keys,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(action),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
