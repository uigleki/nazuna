import 'dart:math' as math;

import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/settings.dart';
import '../data/updates.dart';
import '../library/loudness.dart';
import '../playback/equalizer.dart';
import '../platform/platform.dart';
import 'app_scope.dart';
import 'tokens.dart';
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
  ('Ctrl 1 – 6', l10n.shortcutSection),
  ('Esc', l10n.shortcutBack),
  ('Ctrl Q', l10n.quit),
];

enum _Category {
  general(Icons.tune_rounded),
  home(Icons.home_rounded),
  library(Icons.library_music_rounded),
  playback(Icons.graphic_eq_rounded),
  lyrics(Icons.lyrics_rounded),
  window(Icons.web_asset_rounded),
  keyboard(Icons.keyboard_rounded),
  about(Icons.info_outline_rounded);

  const _Category(this.icon);

  final IconData icon;

  String title(AppLocalizations l10n) => switch (this) {
    general => l10n.general,
    home => l10n.home,
    library => l10n.library,
    playback => l10n.playback,
    lyrics => l10n.lyrics,
    window => l10n.window,
    keyboard => l10n.keyboard,
    about => l10n.about,
  };

  String summary(AppLocalizations l10n, AppPlatform platform) => switch (this) {
    general => l10n.generalSummary,
    home => l10n.homeSummary,
    library => l10n.librarySummary,
    playback when platform is DesktopPlatform => l10n.playbackSummaryDesktop,
    playback => l10n.playbackSummary,
    lyrics when platform is DesktopPlatform => l10n.lyricsSummaryDesktop,
    lyrics => l10n.lyricsSummary,
    window => l10n.windowSummary,
    keyboard => l10n.keyboardSummary,
    about => l10n.aboutSummary,
  };

  static List<_Category> on(AppPlatform platform) => [
    general,
    home,
    library,
    playback,
    lyrics,
    if (platform is DesktopPlatform) ...[window, keyboard],
    about,
  ];
}

/// The categories, each opening its own page, or beside it when there is room for both.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  _Category? _selected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final categories = _Category.on(context.app.platform);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Material 3's list-detail layout, in two panes from an expanded window up.
        final split =
            WindowClass.of(constraints.maxWidth).index >=
            WindowClass.expanded.index;
        final selected = _selected ?? categories.first;
        final list = _Page(
          title: l10n.settings,
          children: (context) => [
            for (final category in categories)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: split ? Space.m : 0),
                child: ListTile(
                  shape: split
                      ? const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(
                            Radius.circular(Corner.large),
                          ),
                        )
                      : null,
                  leading: Icon(category.icon),
                  title: Text(category.title(l10n)),
                  subtitle: Text(category.summary(l10n, context.app.platform)),
                  selected: split && category == selected,
                  selectedColor: colors.onSecondaryContainer,
                  selectedTileColor: colors.secondaryContainer,
                  onTap: split
                      ? () => setState(() => _selected = category)
                      : () => PageOpener.of(context)(
                          _CategoryPage(category: category),
                        ),
                ),
              ),
            if (context.app.platform case final DesktopPlatform platform) ...[
              const Divider(),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: split ? Space.m : 0),
                child: ListTile(
                  leading: const Icon(Icons.power_settings_new_rounded),
                  title: Text(l10n.quit),
                  onTap: platform.quit,
                ),
              ),
            ],
          ],
        );
        if (!split) return list;
        return Row(
          children: [
            // Material 3's fixed width for the first of two panes
            SizedBox(width: 360, child: list),
            const VerticalDivider(width: 1),
            Expanded(
              child: _CategoryPage(
                key: ValueKey(selected),
                category: selected,
                beside: true,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A page of settings, following every change to them.
class _Page extends StatelessWidget {
  const _Page({
    required this.title,
    required this.children,
    this.beside = false,
  });

  final String title;
  final List<Widget> Function(BuildContext context) children;

  /// Shown beside the list it was chosen from, so there is nothing to go back to.
  final bool beside;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: Text(title),
        automaticallyImplyLeading: !beside,
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([app.settings, app.library, app.updates]),
        builder: (context, _) => Align(
          alignment: AlignmentDirectional.topStart,
          // Material 3's widest pane of the medium window class, past which lines of settings grow too long to read.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: ListView(
              padding: EdgeInsets.only(bottom: bottomInset(context)),
              children: children(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.l, Space.xl, Space.l, Space.s),
    child: Text(
      text,
      style: context.text.titleSmall!.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

class _CategoryPage extends StatelessWidget {
  const _CategoryPage({super.key, required this.category, this.beside = false});

  final _Category category;
  final bool beside;

  @override
  Widget build(BuildContext context) => _Page(
    title: category.title(context.l10n),
    beside: beside,
    children: (context) => switch (category) {
      _Category.general => _general(context),
      _Category.home => _home(context),
      _Category.library => _library(context),
      _Category.playback => _playback(context),
      _Category.lyrics => _lyrics(context),
      _Category.window => _window(context),
      _Category.keyboard => _keyboard(context),
      _Category.about => _about(context),
    },
  );

  List<Widget> _general(BuildContext context) {
    final settings = context.app.settings;
    final l10n = context.l10n;
    return [
      _Choice(
        title: l10n.language,
        icon: Icons.language_rounded,
        value: settings.language == null
            ? null
            : languageOf(settings.language!),
        choices: {null: l10n.followSystem, ...languages},
        locales: {for (final tag in languages.keys) tag: localeFromTag(tag)},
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
      SwitchListTile(
        secondary: const Icon(Icons.contrast_rounded),
        title: Text(l10n.pureBlack),
        subtitle: Text(l10n.pureBlackHint),
        value: settings.pureBlack,
        onChanged: settings.theme == ThemeChoice.light
            ? null
            : (v) => settings.pureBlack = v,
      ),
      SwitchListTile(
        secondary: const Icon(Icons.palette_outlined),
        title: Text(l10n.coverColors),
        subtitle: Text(l10n.coverColorsHint),
        value: settings.coverColors,
        onChanged: (v) => settings.coverColors = v,
      ),
      _Choice(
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
      _Heading(l10n.backup),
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
    ];
  }

  Future<void> _saveBackup(BuildContext context) async {
    final app = context.app;
    final l10n = context.l10n;
    // The window may switch its layout while the dialog is open, and unmount [context]
    final root = Navigator.of(context, rootNavigator: true).context;
    final bool saved;
    try {
      saved = await app.platform.saveBackup(
        l10n.saveBackup,
        await app.backup.write(),
      );
    } on Exception catch (error) {
      if (root.mounted) {
        showMessage(root, l10n.saveBackupFailed(reasonOf(error)));
      }
      return;
    }
    if (saved && root.mounted) showMessage(root, l10n.savedBackup);
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final app = context.app;
    final l10n = context.l10n;
    final root = Navigator.of(context, rootNavigator: true).context;
    final String before;
    try {
      final text = await app.platform.openBackup(l10n.restoreBackup);
      if (text == null) return;
      before = await app.backup.write();
      await app.backup.restore(text);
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
      showUndo(root, l10n.restoredBackup, () => app.backup.restore(before));
    }
  }

  List<Widget> _home(BuildContext context) {
    final settings = context.app.settings;
    final l10n = context.l10n;
    return [
      _Heading(l10n.sections),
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
    ];
  }

  List<Widget> _library(BuildContext context) {
    final app = context.app;
    final settings = app.settings;
    final platform = app.platform;
    final l10n = context.l10n;
    return [
      if (platform is DesktopPlatform) ...[
        _Heading(l10n.musicFolders),
        for (final folder in platform.folders)
          ListTile(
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
          leading: const Icon(Icons.add_rounded),
          title: Text(l10n.addFolder),
          onTap: () async {
            final folder = await platform.pickFolder(l10n.addFolder);
            if (folder == null || platform.folders.contains(folder)) return;
            settings.setFolders([...platform.folders, folder]);
            app.library.rescanSoon();
          },
        ),
      ],
      if (platform is AndroidPlatform)
        ListTile(
          leading: const Icon(Icons.folder_rounded),
          title: Text(l10n.musicFolders),
          subtitle: Text(l10n.musicFoldersHint),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => PageOpener.of(context)(
            _Page(
              title: l10n.musicFolders,
              children: (context) => [
                FolderTree(
                  folders: platform.foundFolders,
                  settings: settings,
                  onChanged: app.library.rescanSoon,
                ),
              ],
            ),
          ),
        ),
      if (platform is DesktopPlatform) _Heading(l10n.songs),
      _SliderTile(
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
          app.library.scanning
              ? l10n.scanning
              : l10n.songCount(app.library.songs.length),
        ),
        onTap: app.library.scanning ? null : app.library.scanNow,
      ),
      ListTile(
        leading: const Icon(Icons.history_toggle_off_rounded),
        title: Text(l10n.forgetHistory),
        subtitle: Text(l10n.forgetHistoryHint),
        onTap: () async {
          final undo = await app.stats.forget();
          if (context.mounted) showUndo(context, l10n.clearedHistory, undo);
        },
      ),
    ];
  }

  List<Widget> _playback(BuildContext context) {
    final settings = context.app.settings;
    final gain = settings.replayGain;
    final on = gain.mode != ReplayGainMode.off;
    final l10n = context.l10n;
    return [
      SwitchListTile(
        secondary: const Icon(Icons.blur_linear_rounded),
        title: Text(l10n.fadeOnPause),
        subtitle: Text(l10n.fadeOnPauseHint),
        value: settings.fades,
        onChanged: (v) => settings.fades = v,
      ),
      SwitchListTile(
        secondary: const Icon(Icons.fast_forward_rounded),
        title: Text(l10n.skipSilence),
        subtitle: Text(l10n.skipSilenceHint),
        value: settings.skipSilence,
        onChanged: (v) => settings.skipSilence = v,
      ),
      ListTile(
        leading: const Icon(Icons.graphic_eq_rounded),
        title: Text(l10n.equalizer),
        subtitle: Text(
          settings.equalizer.on
              ? _presetName(l10n, settings.equalizer.preset)
              : l10n.off,
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => PageOpener.of(context)(
          _Page(
            title: l10n.equalizer,
            children: (context) => [_EqualizerView(settings: settings)],
          ),
        ),
      ),
      _Heading(l10n.replayGain),
      _Choice(
        title: l10n.replayGainMode,
        icon: Icons.equalizer_rounded,
        value: gain.mode,
        choices: {
          ReplayGainMode.off: l10n.off,
          ReplayGainMode.track: l10n.replayGainTrack,
          ReplayGainMode.album: l10n.replayGainAlbum,
        },
        onChanged: (mode) => settings.replayGain = gain.copyWith(mode: mode),
      ),
      _SliderTile(
        title: l10n.preamp,
        icon: Icons.volume_up_rounded,
        value: gain.preamp,
        min: -replayGainRange,
        max: replayGainRange,
        divisions: (replayGainRange * 4).round(),
        label: (db) => l10n.decibels(_gain(db)),
        enabled: on,
        onChanged: (db) => settings.replayGain = gain.copyWith(preamp: db),
      ),
      _SliderTile(
        title: l10n.untaggedGain,
        icon: Icons.label_off_outlined,
        value: gain.untagged,
        min: -replayGainRange,
        max: replayGainRange,
        divisions: (replayGainRange * 4).round(),
        label: (db) => l10n.decibels(_gain(db)),
        enabled: on,
        onChanged: (db) => settings.replayGain = gain.copyWith(untagged: db),
      ),
      SwitchListTile(
        secondary: const Icon(Icons.vertical_align_top_rounded),
        title: Text(l10n.preventClipping),
        subtitle: Text(l10n.preventClippingHint),
        value: gain.preventClipping,
        onChanged: on
            ? (v) => settings.replayGain = gain.copyWith(preventClipping: v)
            : null,
      ),
      if (context.app.platform is DesktopPlatform) ...[
        _Heading(l10n.output),
        ValueListenableBuilder(
          valueListenable: context.app.player.outputs,
          builder: (context, outputs, _) {
            final output = settings.output;
            return _Choice(
              title: l10n.outputDevice,
              icon: Icons.speaker_rounded,
              value: output,
              choices: {
                null: l10n.followSystem,
                for (final o in outputs) o.name: o.description,
                if (output != null && !outputs.any((o) => o.name == output))
                  output: l10n.outputMissing(output),
              },
              onChanged: (name) => settings.output = name,
            );
          },
        ),
      ],
    ];
  }

  List<Widget> _lyrics(BuildContext context) {
    final settings = context.app.settings;
    final platform = context.app.platform;
    final l10n = context.l10n;
    final size = _SliderTile(
      title: l10n.lyricsSize,
      icon: Icons.format_size_rounded,
      value: settings.lyricsScale,
      min: lyricsScales.min,
      max: lyricsScales.max,
      divisions: 14,
      label: (v) => '${(v * 100).round()}%',
      onChanged: (v) => settings.lyricsScale = v,
    );
    if (platform is! AndroidPlatform) return [size];
    return [
      ListTile(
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
      _Heading(l10n.player),
      size,
      SwitchListTile(
        secondary: const Icon(Icons.light_mode_outlined),
        title: Text(l10n.keepScreenOn),
        subtitle: Text(l10n.keepScreenOnHint),
        value: settings.keepScreenOn,
        onChanged: (v) => settings.keepScreenOn = v,
      ),
      _Heading(l10n.floatingLyrics),
      SwitchListTile(
        secondary: const Icon(Icons.subtitles_outlined),
        title: Text(l10n.floatingLyricsHint),
        value: settings.floatingLyrics,
        onChanged: (on) => on
            ? platform.floatingLyrics.turnOn()
            : settings.floatingLyrics = false,
      ),
      if (settings.floatingLyrics) ...[
        SwitchListTile(
          secondary: const Icon(Icons.lock_outline_rounded),
          title: Text(l10n.floatingLocked),
          subtitle: Text(l10n.floatingLockedHint),
          value: settings.floatingLocked,
          onChanged: (v) => settings.floatingLocked = v,
        ),
        _FloatingLook(settings: settings),
      ],
    ];
  }

  List<Widget> _window(BuildContext context) {
    final settings = context.app.settings;
    final l10n = context.l10n;
    return [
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
    ];
  }

  List<Widget> _about(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final App(:settings, :updates) = context.app;
    final version = l10n.version(updates.running);
    return [
      ListTile(
        leading: const Icon(Icons.music_note_rounded),
        title: const Text('Nazuna'),
        subtitle: Text(version),
      ),
      if (updates.state == UpdateState.available)
        ListTile(
          leading: const Icon(Icons.system_update_alt_rounded),
          title: Text(l10n.updateAvailable(updates.latest)),
          subtitle: Text(l10n.openDownloadPage),
          trailing: const Icon(Icons.open_in_new_rounded),
          selected: true,
          selectedColor: colors.onSecondaryContainer,
          selectedTileColor: colors.secondaryContainer,
          onTap: openLatestRelease,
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
    ];
  }

  List<Widget> _keyboard(BuildContext context) => [
    Padding(
      padding: const EdgeInsets.all(Space.l),
      child: Table(
        columnWidths: const {0: IntrinsicColumnWidth()},
        children: [
          for (final (keys, action) in shortcutHelp(context.l10n))
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    end: Space.xl,
                    bottom: Space.m,
                  ),
                  child: Text(keys, style: context.text.labelLarge),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.m),
                  child: Text(action, style: context.text.bodyLarge),
                ),
              ],
            ),
        ],
      ),
    ),
  ];
}

/// The floating lyrics' size and color, with lines drawn the way the window draws them, as it is hidden while the app is open.
class _FloatingLook extends StatelessWidget {
  const _FloatingLook({required this.settings});

  final Settings settings;

  Future<void> _pickColor(BuildContext context) async {
    final picked = await showColorPickerDialog(
      context,
      Color(settings.floatingColor),
      title: Text(
        context.l10n.customColor,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      pickersEnabled: const {
        ColorPickerType.wheel: true,
        ColorPickerType.primary: false,
        ColorPickerType.accent: false,
      },
      enableShadesSelection: false,
      showColorCode: true,
    );
    settings.floatingColor = picked.toARGB32();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final color = Color(settings.floatingColor);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.xl, Space.l),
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
              const SizedBox(width: Space.l),
              Expanded(
                child: Wrap(
                  children: [
                    for (final value in floatingLyricsColors)
                      _Swatch(
                        color: Color(value),
                        selected: value == settings.floatingColor,
                        onTap: () => settings.floatingColor = value,
                      ),
                    if (!floatingLyricsColors.contains(settings.floatingColor))
                      _Swatch(
                        color: color,
                        selected: true,
                        onTap: () => _pickColor(context),
                      ),
                    IconButton(
                      tooltip: l10n.customColor,
                      icon: const Icon(Icons.colorize_rounded),
                      onPressed: () => _pickColor(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.l),
          Container(
            padding: const EdgeInsets.all(Space.l),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(Corner.medium),
            ),
            child: Column(
              children: [
                _FloatingLine(
                  l10n.floatingPreview,
                  size: settings.floatingSize,
                  color: color,
                ),
                _FloatingLine(
                  l10n.floatingPreviewNext,
                  size: settings.floatingSize * 0.8,
                  color: Colors.white,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingLine extends StatelessWidget {
  const _FloatingLine(this.text, {required this.size, required this.color});

  final String text;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    Text line({Color? color, Paint? foreground}) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: size,
        height: 1.3,
        color: color,
        foreground: foreground,
      ),
    );
    Paint outline(double width, double opacity) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..color = Colors.black.withValues(alpha: opacity);
    return Stack(
      children: [
        ExcludeSemantics(
          child: line(
            foreground: outline(size * 0.26, 0.8)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * 0.09),
          ),
        ),
        ExcludeSemantics(
          child: line(foreground: outline(math.max(size * 0.09, 1), 0.75)),
        ),
        line(color: color),
      ],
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
        child: SizedBox.square(
          dimension: Sizes.target,
          child: Center(
            child: Container(
              width: Sizes.target - Space.s,
              height: Sizes.target - Space.s,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? colors.primary : colors.outlineVariant,
                  width: selected ? 2 : 1,
                ),
              ),
              child: selected
                  ? Icon(
                      Icons.check_rounded,
                      color:
                          ThemeData.estimateBrightnessForColor(color) ==
                              Brightness.dark
                          ? Colors.white
                          : Colors.black,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

String _gain(double db) {
  final text = db.toStringAsFixed(db.roundToDouble() == db ? 0 : 1);
  return db > 0 ? '+$text' : text;
}

/// A setting on a range, set once the slider is let go, since the whole app follows every change.
class _SliderTile extends StatefulWidget {
  const _SliderTile({
    required this.title,
    required this.icon,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.label,
    required this.onChanged,
    this.enabled = true,
  });

  final String title;
  final IconData icon;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double value) label;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  State<_SliderTile> createState() => _SliderTileState();
}

class _SliderTileState extends State<_SliderTile> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final value = _dragging ?? widget.value;
    final label = widget.label(value);
    return ListTile(
      enabled: widget.enabled,
      leading: Icon(widget.icon),
      title: Row(
        children: [
          Expanded(child: Text(widget.title)),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
      subtitle: SliderTheme(
        data: SliderTheme.of(context)
            .copyWith(tickMarkShape: SliderTickMarkShape.noTickMark),
        child: Slider(
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          label: label,
          semanticFormatterCallback: widget.label,
          // A tap would also set it where a finger rests before it scrolls the page
          allowedInteraction: SliderInteraction.slideOnly,
          value: value,
          onChanged: widget.enabled
              ? (v) => setState(() => _dragging = v)
              : null,
          onChangeEnd: (v) {
            setState(() => _dragging = null);
            widget.onChanged(v);
          },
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
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(choices[value]!, locale: locales[value]),
    onTap: () => showPanel<void>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PanelTitle(title),
          for (final MapEntry(key: choice, value: label) in choices.entries)
            ListTile(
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
        ],
      ),
    ),
  );
}

String _presetName(AppLocalizations l10n, EqualizerPreset? preset) =>
    switch (preset) {
      null => l10n.presetCustom,
      EqualizerPreset.flat => l10n.presetFlat,
      EqualizerPreset.bass => l10n.presetBass,
      EqualizerPreset.treble => l10n.presetTreble,
      EqualizerPreset.vocal => l10n.presetVocal,
      EqualizerPreset.rock => l10n.presetRock,
      EqualizerPreset.pop => l10n.presetPop,
      EqualizerPreset.electronic => l10n.presetElectronic,
      EqualizerPreset.jazz => l10n.presetJazz,
      EqualizerPreset.classical => l10n.presetClassical,
    };

class _EqualizerView extends StatefulWidget {
  const _EqualizerView({required this.settings});

  final Settings settings;

  @override
  State<_EqualizerView> createState() => _EqualizerViewState();
}

class _EqualizerViewState extends State<_EqualizerView> {
  /// The gains while a band is dragged, which only the engine hears of.
  List<double>? _dragging;

  Settings get _settings => widget.settings;

  void _keep(Equalizer equalizer) {
    _dragging = null;
    _settings.equalizer = equalizer;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final kept = _settings.equalizer;
    final gains = _dragging ?? kept.gains;
    final shown = kept.copyWith(gains: gains);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.graphic_eq_rounded),
          title: Text(l10n.equalizerOn),
          subtitle: Text(l10n.equalizerHint),
          value: kept.on,
          onChanged: (on) => _keep(kept.copyWith(on: on)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.l,
            vertical: Space.s,
          ),
          child: Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final preset in EqualizerPreset.values)
                ChoiceChip(
                  label: Text(_presetName(l10n, preset)),
                  selected: shown.preset == preset,
                  onSelected: (_) =>
                      _keep(Equalizer(on: true, gains: preset.gains)),
                ),
              if (shown.preset == null)
                ChoiceChip(
                  label: Text(l10n.presetCustom),
                  selected: true,
                  onSelected: (_) {},
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.s, Space.s, Space.s, 0),
          // Sliders five targets long, between their labels
          child: SizedBox(
            height: 5 * Sizes.target + 2 * Space.xxl,
            child: Row(
              children: [
                for (final (i, band) in equalizerBands.indexed)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          _decibels(gains[i]),
                          style: context.text.bodySmall!.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: SliderTheme(
                              data: SliderThemeData(
                                tickMarkShape: SliderTickMarkShape.noTickMark,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Space.m,
                                ),
                              ),
                              child: Slider(
                                value: gains[i],
                                min: -equalizerRange,
                                max: equalizerRange,
                                divisions: (equalizerRange * 4).round(),
                                semanticFormatterCallback: (v) =>
                                    '$band Hz ${l10n.decibels(_decibels(v))}',
                                onChanged: (v) {
                                  final next = [...gains]..[i] = v;
                                  setState(() => _dragging = next);
                                  context.app.player.previewEqualizer(
                                    Equalizer(on: true, gains: next),
                                  );
                                },
                                onChangeEnd: (v) => _keep(
                                  Equalizer(
                                    on: true,
                                    gains: [...gains]..[i] = v,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Text(
                          band < 1000 ? '$band' : '${band ~/ 1000}k',
                          style: context.text.bodySmall!.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.s,
            Space.s,
            Space.s,
            Space.l,
          ),
          child: TextButton.icon(
            onPressed: shown.preset == EqualizerPreset.flat
                ? null
                : () => _keep(kept.copyWith(gains: EqualizerPreset.flat.gains)),
            icon: const Icon(Icons.restart_alt_rounded),
            label: Text(l10n.reset),
          ),
        ),
      ],
    );
  }

  static String _decibels(double db) =>
      '${db > 0 ? '+' : ''}${db.toStringAsFixed(db == db.roundToDouble() ? 0 : 1)}';
}
