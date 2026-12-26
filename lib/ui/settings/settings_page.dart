import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../platform/platform.dart';
import '../l10n.dart';
import '../song_actions.dart';
import '../tokens.dart';
import 'about_settings.dart';
import 'general_settings.dart';
import 'home_settings.dart';
import 'keyboard_help.dart';
import 'library_settings.dart';
import 'lyrics_settings.dart';
import 'playback_settings.dart';
import 'settings_tiles.dart';
import 'window_settings.dart';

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
    final categories = _Category.on(context.read<AppPlatform>());
    return LayoutBuilder(
      builder: (context, constraints) {
        // Material 3's list-detail layout, in two panes from an expanded window up.
        final split =
            WindowClass.of(constraints.maxWidth).index >=
            WindowClass.expanded.index;
        final selected = _selected ?? categories.first;
        final list = SettingsScaffold(
          title: l10n.settings,
          body: SettingsList(
            children: [
              for (final category in categories)
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: split ? Space.m : 0,
                  ),
                  child: Builder(
                    builder: (context) => ListTile(
                      shape: split
                          ? const RoundedRectangleBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(Corner.large),
                              ),
                            )
                          : null,
                      leading: Icon(category.icon),
                      title: Text(category.title(l10n)),
                      subtitle: Text(
                        category.summary(l10n, context.read<AppPlatform>()),
                      ),
                      selected: split && category == selected,
                      selectedColor: Theme.of(context)
                          .colorScheme
                          .onSecondaryContainer,
                      selectedTileColor: Theme.of(context)
                          .colorScheme
                          .secondaryContainer,
                      onTap: split
                          ? () => setState(() => _selected = category)
                          : () => PageOpener.of(context)(
                              _CategoryPage(category: category),
                            ),
                    ),
                  ),
                ),
              if (context.read<AppPlatform>()
                  case final DesktopPlatform platform) ...[
                const Divider(),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: split ? Space.m : 0,
                  ),
                  child: ListTile(
                    leading: const Icon(Icons.power_settings_new_rounded),
                    title: Text(l10n.quit),
                    onTap: platform.quit,
                  ),
                ),
              ],
            ],
          ),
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

class _CategoryPage extends StatelessWidget {
  const _CategoryPage({super.key, required this.category, this.beside = false});

  final _Category category;
  final bool beside;

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: category.title(context.l10n),
    beside: beside,
    body: switch (category) {
      _Category.general => const GeneralSettings(),
      _Category.home => const HomeSettings(),
      _Category.library => const LibrarySettings(),
      _Category.playback => const PlaybackSettings(),
      _Category.lyrics => const LyricsSettings(),
      _Category.window => const WindowSettings(),
      _Category.keyboard => const KeyboardHelp(),
      _Category.about => const AboutSettings(),
    },
  );
}
