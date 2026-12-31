import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../artwork/colors.dart';
import '../data/collections.dart';
import '../data/settings.dart';
import '../data/updates.dart';
import '../library/library.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import 'above_player.dart';
import 'behind_player.dart';
import 'home.dart';
import 'keyboard_shortcuts.dart';
import 'l10n.dart';
import 'messages.dart';
import 'navigation.dart';
import 'page_opener.dart';
import 'player/player_sheet.dart';
import 'player/sheet_controller.dart';
import 'player/sheet_layout.dart';
import 'selection.dart';
import 'settings/settings_page.dart';
import 'system_gestures.dart';
import 'theme.dart';

class NazunaApp extends StatefulWidget {
  const NazunaApp({super.key});

  @override
  State<NazunaApp> createState() => _NazunaAppState();
}

class _NazunaAppState extends State<NazunaApp> {
  late final _library = context.read<Library>();

  Timer? _grouping;

  @override
  void initState() {
    super.initState();
    _library.addListener(_groupSongs);
    _groupSongs();
  }

  @override
  void dispose() {
    _grouping?.cancel();
    _library.removeListener(_groupSongs);
    super.dispose();
  }

  /// Groups the songs ahead of the first visit to a section, since spelling every name takes longer than a frame.
  void _groupSongs() {
    // Each part of a first scan would undo the work
    if (_library.scanning) return;
    final groups = [
      () => _library.artists,
      () => _library.albums,
      () => _library.genres,
      () => _library.folders,
    ].iterator;
    _grouping?.cancel();
    _grouping = Timer.periodic(const Duration(milliseconds: 300), (timer) {
      groups.moveNext() ? groups.current() : timer.cancel();
    });
  }

  @override
  Widget build(BuildContext context) => const AppFrame(home: Shell());
}

/// The language and the themes from the settings, around [home].
class AppFrame extends StatelessWidget {
  const AppFrame({super.key, required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    // Settings change with every step of the volume, which must not rebuild the themes
    final (language, theme, pureBlack) = context.select(
      (Settings s) => (s.language, s.theme, s.pureBlack),
    );
    return MaterialApp(
      title: 'Nazuna',
      debugShowCheckedModeBanner: false,
      locale: language == null ? null : localeFromTag(language),
      supportedLocales: supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: appTheme(neutralScheme(Brightness.light)),
      darkTheme: appTheme(neutralScheme(Brightness.dark, pureBlack: pureBlack)),
      themeMode: switch (theme) {
        ThemeChoice.system => ThemeMode.system,
        ThemeChoice.light => ThemeMode.light,
        ThemeChoice.dark => ThemeMode.dark,
      },
      builder: (_, child) => SystemGestures(child: child!),
      home: home,
    );
  }
}

/// The library with the player above it.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _settings = context.read<Settings>();
  late final _library = context.read<Library>();
  late final _player = context.read<PlayerController>();
  late final _platform = context.read<AppPlatform>();
  late final _updates = context.read<Updates>();

  late final sheet = SheetController(this, _settings);
  final _home = HomeController();
  final _navigator = GlobalKey<NavigatorState>();

  /// The page the sidebar opened last.
  Route<void>? _beside;
  StreamSubscription<String>? _problems;
  StreamSubscription<void>? _unsaved;
  StreamSubscription<void>? _opened;
  bool _peeking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_onFocus);
    _player.addListener(_onPlayer);
    _settings.addListener(_leaveHidden);
    _leaveHidden();
    _problems = _player.problems.listen((title) {
      if (mounted) showMessage(context, context.l10n.couldNotPlay(title));
    });
    _unsaved = context.read<Collections>().unsaved.listen((_) {
      if (mounted) showMessage(context, context.l10n.notSaved);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Until now, the focus is with the widgets this one took the place of
      _onFocus();
      // It tells of its state at once, which is too early while widgets are built
      _lookForUpdate();
    });
    if (_platform case final AndroidPlatform platform) {
      _opened = platform.homeWidget.opened.listen((_) {
        if (_player.song != null) sheet.expand();
      });
    }
  }

  Future<void> _lookForUpdate() async {
    if (!_settings.checkForUpdates) return;
    await _updates.checkDaily();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final inFront = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (!mounted ||
        !inFront ||
        _updates.state != UpdateState.available ||
        _settings.announcedUpdate == _updates.latest) {
      return;
    }
    _settings.announcedUpdate = _updates.latest;
    final l10n = context.l10n;
    showMessage(
      context,
      l10n.updateAvailable(_updates.latest),
      action: (l10n.view, openLatestRelease),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sheet.calm = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_onFocus);
    _problems?.cancel();
    _unsaved?.cancel();
    _opened?.cancel();
    _player.removeListener(_onPlayer);
    _settings.removeListener(_leaveHidden);
    sheet.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _library.rescanSoon();
      _resendBack();
      unawaited(_lookForUpdate());
    } else {
      _player.flush();
    }
  }

  double _keyboard = 0;

  /// Android hides the keyboard on back without taking the focus from the field, which would go on blinking with nothing to type with.
  @override
  void didChangeMetrics() {
    final keyboard = View.of(context).viewInsets.bottom;
    if (keyboard == 0 && _keyboard > 0) {
      if (focusedField != null) FocusManager.instance.primaryFocus?.unfocus();
    }
    _keyboard = keyboard;
  }

  /// The sheet is gone once nothing is left to play, so it must not keep covering the library.
  void _onPlayer() {
    if (_player.song != null || !sheet.isOpen) return;
    sheet
      ..collapse()
      ..open.jump(0);
  }

  void _leaveHidden() {
    final visible = _settings.visibleSections;
    if (!visible.contains(_home.section.value)) {
      _home.section.value = visible.first;
    }
  }

  // --- Input method --------------------------------------------------------

  bool? _inputMethod;

  void _onFocus() {
    final on = !(focusedField?.readOnly ?? true);
    if (on == _inputMethod) return;
    _inputMethod = on;
    if (_platform case final DesktopPlatform platform) {
      unawaited(platform.setInputMethod(on: on));
    }
  }

  // --- Back ----------------------------------------------------------------

  /// The engine outlives Android's activity, and a new activity starts out taking back for itself.
  void _resendBack() => SystemNavigator.setFrameworkHandlesBack(
    sheet.isOpen ||
        SongSelection.picking.value ||
        _navigator.currentState!.canPop() ||
        Navigator.canPop(context),
  );

  void _back() {
    if (sheet.isOpen) {
      sheet.collapse();
    } else {
      _navigator.currentState!.maybePop();
    }
  }

  void _escape() {
    if (focusedField?.controller != _home.text) return _back();
    _home.text.text.isEmpty
        ? FocusManager.instance.primaryFocus?.unfocus()
        : _home.clear();
  }

  bool get _ownsBack =>
      sheet.isOpen && (ModalRoute.of(context)?.isCurrent ?? true);

  /// Some Android skins end a back swipe with a back press of its own, and only then cancel the swipe.
  /// The page the swipe began to close would otherwise wait for an end that never comes, and keep ignoring touches.
  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (backEvent.isButtonEvent) {
      final pages = _navigator.currentState;
      if (pages != null && pages.userGestureInProgress) {
        pages.didStopUserGesture();
      }
    }
    if (!_ownsBack) return false;
    _peeking = !backEvent.isButtonEvent;
    if (_peeking && !sheet.calm) sheet.startPeek();
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (_peeking && !sheet.calm) sheet.peekBack(backEvent.progress);
  }

  @override
  void handleCommitBackGesture() {
    _peeking = false;
    sheet.collapse();
  }

  @override
  void handleCancelBackGesture() {
    if (!_peeking) return;
    _peeking = false;
    sheet.expand();
  }

  // --- Pages ---------------------------------------------------------------

  Route<void> _open(Widget page) {
    sheet.collapse();
    final route = MaterialPageRoute<void>(
      // A back swipe over the player closes the player, not the page too.
      builder: (_) => ListenableBuilder(
        listenable: sheet,
        builder: (context, child) =>
            PopScope(canPop: !sheet.isOpen, child: child!),
        child: page,
      ),
    );
    _navigator.currentState!.push(route);
    return route;
  }

  /// Opens the page the sidebar calls [id], in place of any others.
  void _openBeside(Object id, Widget page) {
    _navigator.currentState!.popUntil((route) => route.isFirst);
    final route = _beside = _open(page);
    _home.page.value = id;
    route.popped.then((_) {
      if (identical(route, _beside)) _home.page.value = null;
    });
  }

  void _goHome() {
    sheet.collapse();
    _navigator.currentState!.popUntil((route) => route.isFirst);
  }

  void _goTo(Section section) {
    _goHome();
    _home.section.value = section;
  }

  void _search() {
    _goHome();
    if (_settings.visibleSections.contains(Section.songs)) {
      _home.section.value = Section.songs;
    }
    _home.focus.requestFocus();
    _home.text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _home.text.text.length,
    );
  }

  void _showPage(PlayerPage page) {
    // Side by side with the cover, there is no page to go back to
    final leave =
        sheet.isOpen &&
        sheet.page == page &&
        sheetModeFor(MediaQuery.sizeOf(context)) == SheetMode.phone;
    sheet
      ..page = leave ? PlayerPage.cover : page
      ..expand();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final navigator = NavigatorPopHandler(
      onPopWithResult: (_) => _back(),
      child: Navigator(
        key: _navigator,
        onGenerateRoute: (_) =>
            MaterialPageRoute<void>(builder: (_) => HomePage(home: _home)),
      ),
    );
    return PageOpener(
      open: _open,
      child: ListenableBuilder(
        listenable: sheet,
        builder: (context, child) =>
            PopScope(canPop: !sheet.isOpen, child: child!),
        child: KeyboardShortcuts(
          onSection: _goTo,
          onSearch: _search,
          onEscape: _escape,
          onPlayer: () => sheet.isOpen ? sheet.collapse() : sheet.expand(),
          onPage: _showPage,
          child: MessagePlace(
            sheet: sheet,
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              // Shows through as the page dims behind the player
              backgroundColor: Theme.of(context).colorScheme.scrim,
              // The place of messages must not rebuild what uses the theme
              body: Theme(
                data: Theme.of(context),
                child: AnnotatedRegion(
                  value:
                      (dark
                              ? SystemUiOverlayStyle.light
                              : SystemUiOverlayStyle.dark)
                          .copyWith(
                            statusBarColor: Colors.transparent,
                            systemNavigationBarColor: Colors.transparent,
                          ),
                  child: Stack(
                    children: [
                      BehindPlayer(
                        sheet: sheet,
                        child: AbovePlayer(
                          child: Row(
                            children: [
                              if (desktop)
                                Sidebar(
                                  home: _home,
                                  onSection: _goTo,
                                  onOpen: _openBeside,
                                )
                              else if (hasRail(context))
                                SectionRail(
                                  home: _home,
                                  onSection: _goTo,
                                  onSettings: () => _openBeside(
                                    'settings',
                                    const SettingsPage(),
                                  ),
                                ),
                              Expanded(child: navigator),
                            ],
                          ),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: _player,
                        builder: (context, child) => _player.song == null
                            ? const SizedBox.shrink()
                            : child!,
                        child: PlayerSheet(controller: sheet),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
