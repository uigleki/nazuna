import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../platform/platform.dart';
import 'app_scope.dart';
import 'folder_tree.dart';
import 'l10n.dart';
import 'pages.dart';
import 'song_actions.dart';

List<(String, String)> shortcutHelp(AppLocalizations l10n) => [
  ('Space', l10n.shortcutPlayPause),
  ('← →', l10n.shortcutSeek),
  ('Ctrl ← →', l10n.shortcutPreviousNext),
  ('Ctrl ↑ ↓', l10n.shortcutVolume),
  ('M', l10n.shortcutMute),
  ('S', l10n.shortcutShuffle),
  ('R', l10n.shortcutRepeat),
  ('F', l10n.shortcutFavorite),
  ('P', l10n.shortcutPlayer),
  ('L', l10n.shortcutLyrics),
  ('Q', l10n.shortcutQueue),
  ('Ctrl F', l10n.shortcutSearch),
  ('Ctrl 1 – 5', l10n.shortcutSection),
  ('Esc', l10n.shortcutBack),
];

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final settings = app.settings;
    final platform = app.platform;
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      child: Text(
        text,
        style: TextStyle(color: colors.primary, fontWeight: FontWeight.w600),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings),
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
                heading(l10n.general),
                _Choice(
                  title: l10n.language,
                  icon: Icons.language_rounded,
                  value: settings.language == null
                      ? null
                      : languageOf(settings.language!),
                  choices: {null: l10n.followSystem, ...languages},
                  locales: {
                    for (final tag in languages.keys) tag: localeFromTag(tag),
                  },
                  onChanged: (tag) => settings.language = tag,
                ),
                _Choice(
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
                heading(l10n.sections),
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
                        title: Text(section.label(l10n)),
                        leading: Checkbox(
                          value: !settings.hidden.contains(section),
                          onChanged: (v) => settings.setHidden(section, !v!),
                        ),
                        trailing: ReorderableDragStartListener(
                          index: i,
                          child: Icon(
                            Icons.drag_handle_rounded,
                            semanticLabel: l10n.reorder,
                          ),
                        ),
                      ),
                  ],
                ),
                heading(l10n.library),
                if (platform is LinuxPlatform) ...[
                  for (final folder in platform.folders)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      leading: const Icon(Icons.folder_rounded),
                      title: Text(folder),
                      trailing: IconButton(
                        tooltip: l10n.remove,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          final before = settings.folders;
                          final rest = [
                            for (final f in platform.folders)
                              if (f != folder) f,
                          ];
                          settings.setFolders(rest.isEmpty ? null : rest);
                          app.library.rescanSoon();
                          showUndo(context, l10n.removedFolder(folder), () {
                            settings.setFolders(before);
                            app.library.rescanSoon();
                          });
                        },
                      ),
                    ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: const Icon(Icons.add_rounded),
                    title: Text(l10n.addFolder),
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
                  FolderTree(
                    folders: platform.foundFolders,
                    settings: settings,
                    onChanged: app.library.rescanSoon,
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: const Icon(Icons.lyrics_outlined),
                    title: Text(l10n.lyricsFiles),
                    subtitle: Text(
                      settings.lyricsTree == null
                          ? l10n.lyricsFilesHint
                          : l10n.lyricsFilesChosen,
                    ),
                    onTap: () async {
                      final tree = await platform.pickLyricsFolder();
                      if (tree != null) settings.lyricsTree = tree;
                    },
                  ),
                ],
                if (platform is LinuxPlatform) ...[
                  heading(l10n.window),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(l10n.quitOnClose),
                    subtitle: Text(l10n.quitOnCloseHint),
                    value: settings.quitOnClose,
                    onChanged: (v) => settings.quitOnClose = v,
                  ),
                  heading(l10n.keyboard),
                  for (final (keys, action) in shortcutHelp(l10n))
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
                          Expanded(child: Text(action)),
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

/// A setting with a few values, which shows the one it has.
class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.icon,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.locales = const {},
  });

  final String title;
  final IconData icon;
  final T value;
  final Map<T, String> choices;
  final ValueChanged<T> onChanged;

  /// The languages labels are written in, where they differ from the app's.
  final Map<T, Locale> locales;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(choices[value]!, locale: locales[value]),
    onTap: () => showPanel<void>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            title: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          for (final MapEntry(key: choice, value: label) in choices.entries)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(label, locale: locales[choice]),
              selected: choice == value,
              trailing: choice == value
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () {
                Navigator.pop(context);
                onChanged(choice);
              },
            ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}
