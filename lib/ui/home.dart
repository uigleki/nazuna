import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/collections.dart';
import '../data/settings.dart';
import '../library/library.dart';
import 'accent.dart';
import 'l10n.dart';
import 'menu.dart';
import 'pages.dart';
import 'sections.dart';
import 'selection.dart';
import 'settings/settings_page.dart';
import 'song_actions.dart';
import 'tokens.dart';

/// What the search field and the section tabs share with the shortcuts.
class HomeController {
  HomeController() {
    section.addListener(SongSelection.clearActive);
  }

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
}

const _sectionIcons = {
  Section.songs: Icons.music_note_rounded,
  Section.artists: Icons.person_rounded,
  Section.albums: Icons.album_rounded,
  Section.folders: Icons.folder_rounded,
  Section.playlists: Icons.queue_music_rounded,
  Section.genres: Icons.sell_rounded,
};

/// Whether the sections are in a [SectionRail], as Material 3 has it for a window of medium width.
bool hasRail(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return WindowClass.of(size.width) == WindowClass.medium &&
      size.height >= compactHeight;
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<Settings>();
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final sections = settings.visibleSections;
        return Scaffold(
          resizeToAvoidBottomInset: false,
          body: isDesktop(context) || hasRail(context)
              ? _WideHome(home: home)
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

/// Material 3's search bar, filtering the section shown.
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.home, this.actions = const []});

  final HomeController home;

  /// What follows the field inside the bar.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([home.query, home.section]),
    builder: (context, _) => SearchBar(
      controller: home.text,
      focusNode: home.focus,
      textInputAction: TextInputAction.search,
      onChanged: (text) => home.query.value = text,
      hintText: home.section.value.searchHint(context.l10n),
      elevation: const WidgetStatePropertyAll(0),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: Space.l),
      ),
      leading: const Icon(Icons.search_rounded),
      trailing: [
        if (home.query.value.isNotEmpty)
          IconButton(
            tooltip: context.l10n.clear,
            onPressed: home.clear,
            icon: const Icon(Icons.close_rounded),
          ),
        ...actions,
      ],
    ),
  );
}

/// How a section is sorted and laid out.
class ViewButton extends StatelessWidget {
  const ViewButton({super.key, required this.section});

  final Section section;

  /// Whether [section] can be shown in more than one way.
  static bool applies(Section section) => section != Section.playlists;

  @override
  Widget build(BuildContext context) {
    if (!isDesktop(context)) {
      return IconButton(
        tooltip: context.l10n.sortAndLayout,
        icon: const Icon(Icons.sort_rounded),
        onPressed: () =>
            showPanel<void>(context, (_) => _ViewPanel(section: section)),
      );
    }
    final settings = context.read<Settings>();
    final l10n = context.l10n;
    return MenuButton(
      tooltip: l10n.sortAndLayout,
      icon: Icons.sort_rounded,
      items: [
        for (final sort in _sorts(section, settings, l10n))
          MenuAction.choice(
            sort.label,
            sort.choose,
            group: l10n.sort,
            checked: sort.current,
          ),
        for (final (grid, label) in [
          (false, l10n.layoutList),
          (true, l10n.layoutGrid),
        ])
          MenuAction.choice(
            label,
            () => settings.setGrid(section, grid),
            group: l10n.layout,
            checked: grid == settings.isGrid(section),
          ),
      ],
    );
  }
}

typedef _Sort = ({String label, bool current, VoidCallback choose});

/// The ways to sort [section], none for playlists, whose order is the user's own.
List<_Sort> _sorts(Section section, Settings settings, AppLocalizations l10n) {
  List<_Sort> all<T>(
    List<T> sorts,
    T current,
    String Function(T) label,
    void Function(T) choose,
  ) => [
    for (final sort in sorts)
      (
        label: label(sort),
        current: sort == current,
        choose: () => choose(sort),
      ),
  ];
  return switch (section) {
    Section.songs => all(
      SongSort.values,
      settings.sort,
      (sort) => sort.label(l10n),
      (sort) => settings.sort = sort,
    ),
    Section.albums => all(
      AlbumSort.values,
      settings.albumSort,
      (sort) => sort.label(l10n),
      (sort) => settings.albumSort = sort,
    ),
    Section.artists || Section.genres || Section.folders => all(
      GroupSort.values,
      settings.groupSort(section),
      (sort) => sort.label(l10n),
      (sort) => settings.setGroupSort(section, sort),
    ),
    Section.playlists => const [],
  };
}

/// The choices of a [ViewButton] in a sheet, which stays open so that both can be changed.
class _ViewPanel extends StatelessWidget {
  const _ViewPanel({required this.section});

  final Section section;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<Settings>();
    final l10n = context.l10n;
    final inset = panelInset(context);
    Widget title(String text) => Padding(
      padding: EdgeInsets.fromLTRB(inset, 0, inset, Space.s),
      child: Text(
        text,
        style: context.text.titleSmall!.copyWith(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final sorts = _sorts(section, settings, l10n);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title(l10n.sort),
            RadioGroup<int>(
              groupValue: sorts.indexWhere((sort) => sort.current),
              onChanged: (i) => sorts[i!].choose(),
              child: Column(
                children: [
                  for (final (i, sort) in sorts.indexed)
                    RadioListTile<int>(value: i, title: Text(sort.label)),
                ],
              ),
            ),
            const SizedBox(height: Space.l),
            title(l10n.layout),
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: inset),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.view_list_rounded),
                    label: Text(l10n.layoutList),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.grid_view_rounded),
                    label: Text(l10n.layoutGrid),
                  ),
                ],
                selected: {settings.isGrid(section)},
                onSelectionChanged: (grid) =>
                    settings.setGrid(section, grid.single),
              ),
            ),
          ],
        );
      },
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

class _PhoneHomeState extends State<_PhoneHome>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(
    length: widget.sections.length,
    vsync: this,
    initialIndex: math.max(
      0,
      widget.sections.indexOf(widget.home.section.value),
    ),
  );

  @override
  void initState() {
    super.initState();
    widget.home.section.addListener(_goToSection);
    _tabs.addListener(_onTab);
  }

  @override
  void dispose() {
    widget.home.section.removeListener(_goToSection);
    _tabs.dispose();
    super.dispose();
  }

  void _goToSection() {
    final to = widget.sections.indexOf(widget.home.section.value);
    if (to < 0 || _tabs.index == to) return;
    _tabs.animateTo(
      to,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : null,
    );
  }

  void _onTab() => widget.home.section.value = widget.sections[_tabs.index];

  @override
  Widget build(BuildContext context) {
    final home = widget.home;
    final media = MediaQuery.of(context);
    final margin = WindowClass.of(media.size.width).margin;
    return Column(
      children: [
        SizedBox(height: media.viewPadding.top + Space.s),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          child: SearchField(
            home: home,
            actions: [
              ValueListenableBuilder(
                valueListenable: home.section,
                builder: (_, section, _) => ViewButton.applies(section)
                    ? ViewButton(section: section)
                    : const SizedBox.shrink(),
              ),
              IconButton(
                tooltip: context.l10n.settings,
                onPressed: () => PageOpener.of(context)(const SettingsPage()),
                icon: const Icon(Icons.settings_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.s),
        Accent(
          child: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: EdgeInsets.symmetric(horizontal: margin - Space.l),
            tabs: [
              for (final section in widget.sections)
                Tab(text: section.label(context.l10n)),
            ],
          ),
        ),
        Expanded(
          // A narrow window has no other way to reach the pages whose tabs have slid out of view.
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                ...ScrollConfiguration.of(context).dragDevices,
                PointerDeviceKind.mouse,
              },
            ),
            child: TabBarView(
              controller: _tabs,
              children: [
                for (final section in widget.sections)
                  _QueryInView(
                    tabs: _tabs,
                    index: widget.sections.indexOf(section),
                    query: home.query,
                    builder: (query) =>
                        SectionView(section: section, query: query),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The section beside the [Sidebar] or the [SectionRail].
class _WideHome extends StatelessWidget {
  const _WideHome({required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final library = context.read<Library>();
    final margin = WindowClass.of(MediaQuery.sizeOf(context).width).margin;
    return ListenableBuilder(
      listenable: home.section,
      builder: (context, _) {
        final section = home.section.value;
        return Column(
          children: [
            SizedBox(height: MediaQuery.viewPaddingOf(context).top),
            // Material 3's small top app bar, with the search in it.
            SizedBox(
              height: Sizes.bar,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: margin),
                child: Row(
                  spacing: Space.s,
                  children: [
                    Text(
                      section.label(context.l10n),
                      style: context.text.titleLarge,
                    ),
                    if (section == Section.songs)
                      ListenableBuilder(
                        listenable: library,
                        builder: (context, _) => Text(
                          '${library.songs.length}',
                          style: context.text.bodyMedium!.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                    const Spacer(),
                    if (ViewButton.applies(section))
                      ViewButton(section: section),
                    Flexible(
                      child: ConstrainedBox(
                        // Material 3's widest search bar
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: SearchField(home: home),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SectionView(
                key: ValueKey(section),
                section: section,
                query: home.query,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The navigation of a window of medium width, which stays while pages change beside it.
class SectionRail extends StatelessWidget {
  const SectionRail({
    super.key,
    required this.home,
    required this.onSection,
    required this.onSettings,
  });

  final HomeController home;
  final ValueChanged<Section> onSection;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<Settings>();
    return ListenableBuilder(
      listenable: Listenable.merge([settings, home.section]),
      builder: (context, _) {
        final sections = settings.visibleSections;
        final selected = sections.indexOf(home.section.value);
        return Accent(
          child: NavigationRail(
            labelType: NavigationRailLabelType.all,
            scrollable: true,
            destinations: [
              for (final section in sections)
                NavigationRailDestination(
                  icon: Icon(_sectionIcons[section]),
                  label: Text(section.label(context.l10n)),
                ),
            ],
            selectedIndex: selected < 0 ? null : selected,
            onDestinationSelected: (i) => onSection(sections[i]),
            trailingAtBottom: true,
            trailing: Padding(
              padding: EdgeInsets.only(bottom: bottomInset(context)),
              child: IconButton(
                tooltip: context.l10n.settings,
                onPressed: onSettings,
                icon: const Icon(Icons.settings_rounded),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The desktop's navigation, Material 3's standard navigation drawer, which stays while pages change beside it.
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

  /// Flutter's width of a Material drawer.
  static const width = 304.0;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<Settings>();
    final collections = context.read<Collections>();
    return SizedBox(
      width: width,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          settings,
          collections,
          home.section,
          home.page,
        ]),
        builder: (context, _) {
          final sections = settings.visibleSections;
          final playlists = collections.playlists;
          final page = home.page.value;
          final destinations = <(Object, IconData, String, VoidCallback)>[
            for (final section in sections)
              (
                section,
                _sectionIcons[section]!,
                section.label(context.l10n),
                () => onSection(section),
              ),
            (
              'favorites',
              Icons.favorite_rounded,
              context.l10n.favorites,
              () => onOpen('favorites', const GroupPage.favorites()),
            ),
            for (final playlist in playlists)
              (
                playlist.id,
                Icons.queue_music_rounded,
                playlist.name,
                () => onOpen(playlist.id, GroupPage.playlist(playlist.id)),
              ),
            (
              'settings',
              Icons.settings_rounded,
              context.l10n.settings,
              () => onOpen('settings', const SettingsPage()),
            ),
          ];
          final selected = destinations.indexWhere(
            (d) => page == null ? d.$1 == home.section.value : d.$1 == page,
          );
          NavigationDrawerDestination destination(int i) =>
              NavigationDrawerDestination(
                icon: Icon(destinations[i].$2),
                label: Flexible(
                  child: Text(
                    destinations[i].$3,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              );
          return Accent(
            child: NavigationDrawer(
              selectedIndex: selected < 0 ? null : selected,
              onDestinationSelected: (i) => destinations[i].$4(),
              header: const SizedBox(height: Space.l),
              children: [
                for (var i = 0; i < sections.length; i++) destination(i),
                const Divider(indent: _dividerInset, endIndent: _dividerInset),
                for (var i = sections.length; i < destinations.length - 1; i++)
                  destination(i),
                const Divider(indent: _dividerInset, endIndent: _dividerInset),
                destination(destinations.length - 1),
                SizedBox(height: bottomInset(context)),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Where the drawer's labels start.
  static const _dividerInset = Space.xxl - Space.xs;
}

/// Passes a search on to a tab once the tab is at least partly in view.
/// Tabs once visited live on, and would otherwise all search with every letter typed.
class _QueryInView extends StatefulWidget {
  const _QueryInView({
    required this.tabs,
    required this.index,
    required this.query,
    required this.builder,
  });

  final TabController tabs;
  final int index;
  final ValueNotifier<String> query;
  final Widget Function(ValueNotifier<String> query) builder;

  @override
  State<_QueryInView> createState() => _QueryInViewState();
}

class _QueryInViewState extends State<_QueryInView> {
  late final _query = ValueNotifier(widget.query.value);
  late final _inputs = Listenable.merge([
    widget.query,
    widget.tabs,
    widget.tabs.animation,
  ]);

  @override
  void initState() {
    super.initState();
    _inputs.addListener(_sync);
  }

  @override
  void dispose() {
    _inputs.removeListener(_sync);
    _query.dispose();
    super.dispose();
  }

  void _sync() {
    final tabs = widget.tabs;
    // A tab further away slides in at once, while the animation still passes those between.
    if (tabs.index == widget.index ||
        (tabs.animation!.value - widget.index).abs() < 1) {
      _query.value = widget.query.value;
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(_query);
}
