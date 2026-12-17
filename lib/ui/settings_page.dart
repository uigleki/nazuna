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
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    secondary: const Icon(Icons.subtitles_outlined),
                    title: Text(l10n.floatingLyrics),
                    subtitle: Text(l10n.floatingLyricsHint),
                    value: settings.floatingLyrics,
                    onChanged: (on) => on
                        ? platform.floatingLyrics.turnOn()
                        : settings.floatingLyrics = false,
                  ),
                  if (settings.floatingLyrics) ...[
                    SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      secondary: const Icon(Icons.lock_outline_rounded),
                      title: Text(l10n.floatingLocked),
                      subtitle: Text(l10n.floatingLockedHint),
                      value: settings.floatingLocked,
                      onChanged: (v) => settings.floatingLocked = v,
                    ),
                    _FloatingLook(settings: settings),
                  ],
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

/// The floating lyrics' size and color, with a line drawn the way the window
/// draws it, which is hidden while the app is open.
class _FloatingLook extends StatelessWidget {
  const _FloatingLook({required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final color = Color(settings.floatingColor);
    final style = TextStyle(
      fontSize: settings.floatingSize,
      fontWeight: FontWeight.w700,
      height: 1.3,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(l10n.floatingSize),
              Expanded(
                child: Slider(
                  min: floatingLyricsSizes.min,
                  max: floatingLyricsSizes.max,
                  divisions: (floatingLyricsSizes.max - floatingLyricsSizes.min)
                      .round(),
                  label: settings.floatingSize.round().toString(),
                  value: settings.floatingSize,
                  onChanged: (v) => settings.floatingSize = v,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Text(l10n.floatingColor),
              const SizedBox(width: 16),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final value in floatingLyricsColors)
                      _Swatch(
                        color: Color(value),
                        selected: value == settings.floatingColor,
                        onTap: () => settings.floatingColor = value,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  l10n.floatingPreview,
                  textAlign: TextAlign.center,
                  style: style.copyWith(
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeJoin = StrokeJoin.round
                      ..strokeWidth = (settings.floatingSize * 0.1).clamp(
                        2,
                        double.infinity,
                      )
                      ..color = const Color(0xB3000000),
                  ),
                ),
                Text(
                  l10n.floatingPreview,
                  textAlign: TextAlign.center,
                  style: style.copyWith(color: color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 3 : 1,
            ),
          ),
          child: selected
              ? const Icon(Icons.check_rounded, color: Color(0xFF000000))
              : null,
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
