import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import 'app_scope.dart';
import 'l10n.dart';
import 'pages.dart';
import 'sections.dart';
import 'selection.dart';
import 'settings_page.dart';
import 'song_actions.dart';

/// What the search field and the section tabs share with the shortcuts.
class HomeController {
  final query = ValueNotifier('');
  final text = TextEditingController();
  final focus = FocusNode(debugLabel: 'search');
  final section = ValueNotifier(Section.songs);

  /// The page opened from the sidebar, while it shows.
  final page = ValueNotifier<Object?>(null);

  void clear() {
    text.clear();
    query.value = '';
  }

  void show(Section to, List<Section> visible) {
    if (covered(visible)) clear();
    section.value = to;
  }

  /// Whether search results cover the open section, for want of a visible
  /// Songs section to show them in.
  bool covered(List<Section> visible) =>
      query.value.trim().isNotEmpty && !visible.contains(Section.songs);
}

const _sectionIcons = {
  Section.songs: Icons.music_note_rounded,
  Section.artists: Icons.person_rounded,
  Section.albums: Icons.album_rounded,
  Section.folders: Icons.folder_rounded,
  Section.playlists: Icons.queue_music_rounded,
};

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return ListenableBuilder(
      listenable: app.settings,
      builder: (context, _) {
        final sections = app.settings.visibleSections;
        return Scaffold(
          resizeToAvoidBottomInset: false,
          backgroundColor: Theme.of(context).colorScheme.surface,
          body: isDesktop(context)
              ? _DesktopHome(home: home)
              : _PhoneHome(
                  key: ValueKey(sections.join()),
                  home: home,
                  sections: sections,
                ),
        );
      },
    );
  }
}

class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ValueListenableBuilder(
      valueListenable: home.query,
      builder: (context, query, _) => TextField(
        controller: home.text,
        focusNode: home.focus,
        textInputAction: TextInputAction.search,
        onChanged: (text) {
          home.query.value = text;
          final visible = context.app.settings.visibleSections;
          if (text.isNotEmpty && visible.contains(Section.songs)) {
            home.section.value = Section.songs;
          }
        },
        decoration: InputDecoration(
          hintText: context.l10n.search,
          filled: true,
          fillColor: colors.surfaceContainerHigh,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: query.isEmpty
              ? null
              : IconButton(
                  tooltip: context.l10n.clear,
                  onPressed: home.clear,
                  icon: const Icon(Icons.close_rounded),
                ),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(26),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class ShuffleButton extends StatelessWidget {
  const ShuffleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return ListenableBuilder(
      listenable: app.library,
      builder: (context, _) => FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        onPressed: app.library.songs.isEmpty
            ? null
            : () => app.player.shuffleSongs(app.library.songs, isLibrary: true),
        icon: const Icon(Icons.shuffle_rounded),
        label: Text(context.l10n.shuffle),
      ),
    );
  }
}

class SortButton extends StatelessWidget {
  const SortButton({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.app.settings;
    return PopupMenuButton<SongSort>(
      tooltip: context.l10n.sort,
      useRootNavigator: true,
      icon: const Icon(Icons.sort_rounded),
      initialValue: settings.sort,
      onSelected: (sort) => settings.sort = sort,
      itemBuilder: (_) => [
        for (final sort in SongSort.values)
          PopupMenuItem(value: sort, child: Text(sort.label(context.l10n))),
      ],
    );
  }
}

class _PhoneHome extends StatefulWidget {
  const _PhoneHome({super.key, required this.home, required this.sections});

  final HomeController home;
  final List<Section> sections;

  @override
  State<_PhoneHome> createState() => _PhoneHomeState();
}

class _PhoneHomeState extends State<_PhoneHome> {
  late final _pages = PageController(
    initialPage: widget.sections.indexOf(widget.home.section.value),
  );
  late final _tabs = [for (final _ in widget.sections) GlobalKey()];
  final _tabScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.home.section.addListener(_goToSection);
    _pages.addListener(_scrollTabs);
  }

  @override
  void dispose() {
    widget.home.section.removeListener(_goToSection);
    _pages.dispose();
    _tabScroll.dispose();
    super.dispose();
  }

  void _goToSection() {
    final to = widget.sections.indexOf(widget.home.section.value);
    if (to < 0 || !_pages.hasClients || _pages.page?.round() == to) return;
    MediaQuery.disableAnimationsOf(context)
        ? _pages.jumpToPage(to)
        : _pages.animateToPage(
            to,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
          );
  }

  /// Slides the titles along with the pages, so the current one leads.
  void _scrollTabs() {
    if (!_tabScroll.hasClients) return;
    final page = _pages.page ?? 0;
    double offset(int i) {
      var x = 0.0;
      for (var k = 0; k < i; k++) {
        x += _tabs[k].currentContext?.size?.width ?? 0;
      }
      return x;
    }

    final low = page.floor().clamp(0, _tabs.length - 1);
    final high = page.ceil().clamp(0, _tabs.length - 1);
    final at = offset(low) + (offset(high) - offset(low)) * (page - low);
    _tabScroll.jumpTo(at.clamp(0, _tabScroll.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final home = widget.home;
    final colors = Theme.of(context).colorScheme;
    final media = MediaQuery.of(context);
    final bar = bottomInset(context);
    final keyboard = media.viewInsets.bottom;
    return Stack(
      children: [
        Column(
          children: [
            SizedBox(height: media.viewPadding.top + 8),
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  Expanded(
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: const LinearGradient(
                        colors: [
                          Colors.black,
                          Colors.black,
                          Colors.transparent,
                        ],
                        stops: [0, 0.86, 1],
                      ).createShader,
                      child: SingleChildScrollView(
                        controller: _tabScroll,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(left: 8, right: 120),
                        child: Row(
                          children: [
                            for (final (i, section) in widget.sections.indexed)
                              _TitleTab(
                                key: _tabs[i],
                                label: section.label(context.l10n),
                                index: i,
                                pages: _pages,
                                onTap: () =>
                                    home.show(section, widget.sections),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: home.section,
                    builder: (_, section, _) => section == Section.songs
                        ? const SortButton()
                        : const SizedBox.shrink(),
                  ),
                  IconButton(
                    tooltip: context.l10n.settings,
                    onPressed: () =>
                        PageOpener.of(context)(const SettingsPage()),
                    icon: const Icon(Icons.settings_rounded),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: home.query,
                builder: (context, _, pages) {
                  final covered = home.covered(widget.sections);
                  return Stack(
                    children: [
                      Offstage(offstage: covered, child: pages),
                      if (covered)
                        SectionView(
                          section: Section.songs,
                          query: home.query,
                          bottom: bar + 66,
                        ),
                    ],
                  );
                },
                child: PageView(
                  controller: _pages,
                  // A narrow window has no other way to reach the pages
                  // whose titles have slid out of view.
                  scrollBehavior: ScrollConfiguration.of(context).copyWith(
                    scrollbars: false,
                    dragDevices: {
                      ...ScrollConfiguration.of(context).dragDevices,
                      PointerDeviceKind.mouse,
                    },
                  ),
                  onPageChanged: (i) => home.section.value = widget.sections[i],
                  children: [
                    for (final section in widget.sections)
                      SectionView(
                        section: section,
                        query: home.query,
                        bottom: bar + 66,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Container(
              height: bar + 90,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [colors.surface.withValues(alpha: 0), colors.surface],
                  stops: const [0, 0.6],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: keyboard > 0 ? keyboard + 10 : bar,
          child: ValueListenableBuilder(
            valueListenable: SongSelection.picking,
            builder: (context, picking, child) => IgnorePointer(
              ignoring: picking,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: picking ? 0 : 1,
                child: child,
              ),
            ),
            child: Row(
              spacing: 10,
              children: [
                Expanded(child: SearchField(home: home)),
                const ShuffleButton(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A section title that dims as its page slides away.
class _TitleTab extends StatelessWidget {
  const _TitleTab({
    super.key,
    required this.label,
    required this.index,
    required this.pages,
    required this.onTap,
  });

  final String label;
  final int index;
  final PageController pages;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: AnimatedBuilder(
          animation: pages,
          builder: (context, _) {
            final page = pages.hasClients && pages.position.hasContentDimensions
                ? pages.page!
                : pages.initialPage.toDouble();
            final near = (1 - (page - index).abs()).clamp(0.0, 1.0);
            return Semantics(
              selected: near > 0.5,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 28,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: color.withValues(alpha: 0.32 + 0.68 * near),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DesktopHome extends StatelessWidget {
  const _DesktopHome({required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return ListenableBuilder(
      listenable: Listenable.merge([home.section, home.query]),
      builder: (context, _) {
        final section = home.covered(app.settings.visibleSections)
            ? Section.songs
            : home.section.value;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 20, 12),
              child: Row(
                spacing: 10,
                children: [
                  Text(
                    section.label(context.l10n),
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (section == Section.songs)
                    ListenableBuilder(
                      listenable: app.library,
                      builder: (context, _) => Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          '${app.library.songs.length}',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      spacing: 10,
                      children: [
                        if (section == Section.songs) const SortButton(),
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: SearchField(home: home),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const ShuffleButton(),
                ],
              ),
            ),
            Expanded(
              child: SectionView(
                key: ValueKey(section),
                section: section,
                query: home.query,
                bottom: bottomInset(context),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The desktop's navigation, which stays while pages change beside it.
class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.home,
    required this.onSection,
    required this.onOpen,
  });

  final HomeController home;
  final ValueChanged<Section> onSection;
  final void Function(Object id, Widget page) onOpen;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 212,
      color: colors.surfaceContainerLow,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          app.settings,
          app.collections,
          home.section,
          home.page,
        ]),
        builder: (context, _) => Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
                children: [
                  for (final section in app.settings.visibleSections)
                    _SideItem(
                      icon: _sectionIcons[section]!,
                      label: section.label(context.l10n),
                      selected:
                          home.page.value == null &&
                          home.section.value == section,
                      onTap: () => onSection(section),
                    ),
                  const SizedBox(height: 18),
                  _SideItem(
                    icon: Icons.favorite_rounded,
                    label: context.l10n.favorites,
                    selected: home.page.value == 'favorites',
                    onTap: () =>
                        onOpen('favorites', const GroupPage.favorites()),
                  ),
                  for (final playlist in app.collections.playlists)
                    _SideItem(
                      icon: Icons.queue_music_rounded,
                      label: playlist.name,
                      selected: home.page.value == playlist.id,
                      onTap: () =>
                          onOpen(playlist.id, GroupPage.playlist(playlist.id)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(10, 0, 10, bottomInset(context)),
              child: _SideItem(
                icon: Icons.settings_rounded,
                label: context.l10n.settings,
                selected: home.page.value == 'settings',
                onTap: () => onOpen('settings', const SettingsPage()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = selected ? colors.onSecondaryContainer : colors.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected ? colors.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              spacing: 14,
              children: [
                Icon(icon, size: 21, color: ink),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ink,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
