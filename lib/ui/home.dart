import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/settings.dart';
import '../library/library.dart';
import 'accent.dart';
import 'l10n.dart';
import 'navigation.dart';
import 'page_opener.dart';
import 'player/sheet_layout.dart';
import 'search_field.dart';
import 'sections.dart';
import 'selection.dart';
import 'settings/settings_page.dart';
import 'tokens.dart';
import 'view_button.dart';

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
