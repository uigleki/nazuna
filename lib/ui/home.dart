import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import 'app_scope.dart';
import 'l10n.dart';
import 'menu.dart';
import 'pages.dart';
import 'sections.dart';
import 'selection.dart';
import 'settings_page.dart';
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
    final app = context.app;
    return ListenableBuilder(
      listenable: app.settings,
      builder: (context, _) {
        final sections = app.settings.visibleSections;
        return Scaffold(
          resizeToAvoidBottomInset: false,
          backgroundColor: Theme.of(context).colorScheme.surface,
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

/// Shuffles the whole library, as the screen's main action.
class ShuffleButton extends StatelessWidget {
  const ShuffleButton({super.key, this.lowered = false, this.extended = true});

  /// Whether it sits on a surface of its own, as in the navigation drawer.
  final bool lowered;

  /// Whether it is wide enough for its label.
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return ListenableBuilder(
      listenable: app.library,
      builder: (context, _) {
        final empty = app.library.songs.isEmpty;
        final shuffle = empty
            ? null
            : () => app.player.shuffleSongs(app.library.songs, isLibrary: true);
        const icon = Icon(Icons.shuffle_rounded);
        final label = context.l10n.shuffle;
        final elevation = lowered ? 0.0 : null;
        return extended
            ? FloatingActionButton.extended(
                heroTag: null,
                elevation: elevation,
                onPressed: shuffle,
                icon: icon,
                label: Text(label),
              )
            : FloatingActionButton(
                heroTag: null,
                elevation: elevation,
                tooltip: label,
                onPressed: shuffle,
                child: icon,
              );
      },
    );
  }
}

/// How a section is sorted and laid out.
class ViewButton extends StatelessWidget {
  const ViewButton({super.key, required this.section});

  final Section section;

  /// Whether [section] can be shown in more than one way.
  static bool applies(Section section) => switch (section) {
    Section.songs || Section.artists || Section.albums => true,
    Section.folders || Section.playlists || Section.genres => false,
  };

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
    final settings = context.app.settings;
    final l10n = context.l10n;
    List<MenuEntry> choices<T>(
      String group,
      T current,
      Map<T, String> labels,
      void Function(T) choose,
    ) => [
      for (final MapEntry(key: choice, value: label) in labels.entries)
        MenuEntry.choice(
          label,
          () => choose(choice),
          group: group,
          checked: choice == current,
        ),
    ];
    return MenuButton(
      tooltip: l10n.sortAndLayout,
      icon: Icons.sort_rounded,
      items: [
        if (section == Section.songs)
          ...choices(l10n.sort, settings.sort, {
            for (final sort in SongSort.values) sort: sort.label(l10n),
          }, (sort) => settings.sort = sort),
        if (section == Section.albums)
          ...choices(l10n.sort, settings.albumSort, {
            for (final sort in AlbumSort.values) sort: sort.label(l10n),
          }, (sort) => settings.albumSort = sort),
        ...choices(l10n.layout, settings.isGrid(section), {
          false: l10n.layoutList,
          true: l10n.layoutGrid,
        }, (grid) => settings.setGrid(section, grid)),
      ],
    );
  }
}

/// The choices of a [ViewButton] in a sheet, which stays open so that both can be changed.
class _ViewPanel extends StatelessWidget {
  const _ViewPanel({required this.section});

  final Section section;

  @override
  Widget build(BuildContext context) {
    final settings = context.app.settings;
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
    List<Widget> sorts<T>(
      T current,
      Map<T, String> labels,
      void Function(T) choose,
    ) => [
      title(l10n.sort),
      RadioGroup<T>(
        groupValue: current,
        onChanged: (sort) => choose(sort as T),
        child: Column(
          children: [
            for (final MapEntry(key: sort, value: label) in labels.entries)
              RadioListTile<T>(value: sort, title: Text(label)),
          ],
        ),
      ),
      const SizedBox(height: Space.l),
    ];
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (section == Section.songs)
            ...sorts(settings.sort, {
              for (final sort in SongSort.values) sort: sort.label(l10n),
            }, (sort) => settings.sort = sort),
          if (section == Section.albums)
            ...sorts(settings.albumSort, {
              for (final sort in AlbumSort.values) sort: sort.label(l10n),
            }, (sort) => settings.albumSort = sort),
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
      ),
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
    final bar = bottomInset(context);
    final fab = bar + Space.s;
    return Stack(
      children: [
        Column(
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
                    onPressed: () =>
                        PageOpener.of(context)(const SettingsPage()),
                    icon: const Icon(Icons.settings_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.s),
            TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: EdgeInsets.symmetric(horizontal: margin - Space.l),
              tabs: [
                for (final section in widget.sections)
                  Tab(text: section.label(context.l10n)),
              ],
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
                        builder: (query) => SectionView(
                          section: section,
                          query: query,
                          // Clears the floating button, as Material asks
                          bottom: fab + Sizes.fab + Space.l,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        Positioned(
          right: margin,
          bottom: fab,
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
            child: const ShuffleButton(),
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
    final app = context.app;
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
                        listenable: app.library,
                        builder: (context, _) => Text(
                          '${app.library.songs.length}',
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
                bottom: bottomInset(context),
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
    final app = context.app;
    return ListenableBuilder(
      listenable: Listenable.merge([app.settings, home.section]),
      builder: (context, _) {
        final sections = app.settings.visibleSections;
        final selected = sections.indexOf(home.section.value);
        return NavigationRail(
          labelType: NavigationRailLabelType.all,
          scrollable: true,
          leading: const ShuffleButton(lowered: true, extended: false),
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
    final app = context.app;
    return SizedBox(
      width: width,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          app.settings,
          app.collections,
          home.section,
          home.page,
        ]),
        builder: (context, _) {
          final sections = app.settings.visibleSections;
          final playlists = app.collections.playlists;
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
          // A drawer that stays is square, unlike one that slides over.
          return Theme(
            data: Theme.of(context).copyWith(
              drawerTheme: const DrawerThemeData(
                shape: RoundedRectangleBorder(),
              ),
            ),
            child: NavigationDrawer(
              backgroundColor: Theme.of(context)
                  .colorScheme
                  .surfaceContainerLow,
              selectedIndex: selected < 0 ? null : selected,
              onDestinationSelected: (i) => destinations[i].$4(),
              header: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.m,
                  Space.l,
                  Space.m,
                  Space.s,
                ),
                child: const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ShuffleButton(lowered: true),
                ),
              ),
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
