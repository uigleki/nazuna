import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../data/updates.dart';
import '../platform/platform.dart';
import 'app_scope.dart';
import 'frozen.dart';
import 'home.dart';
import 'l10n.dart';
import 'pages.dart';
import 'player_sheet.dart';
import 'selection.dart';
import 'settings_page.dart';
import 'sheet_layout.dart';
import 'song_actions.dart';
import 'system_gestures.dart';
import 'theme.dart';

class NazunaApp extends StatefulWidget {
  const NazunaApp({super.key, required this.app});

  final App app;

  @override
  State<NazunaApp> createState() => _NazunaAppState();
}

class _NazunaAppState extends State<NazunaApp> {
  late final _home = Shell(app: widget.app);
  late var _looks = _currentLooks;
  late var _colors = _app.artwork.colors;
  Timer? _recolor;
  Timer? _grouping;

  App get _app => widget.app;

  (String?, ThemeChoice, bool, bool) get _currentLooks => (
    _app.settings.language,
    _app.settings.theme,
    _app.settings.coverColors,
    _app.settings.pureBlack,
  );

  @override
  void initState() {
    super.initState();
    _app.settings.addListener(_onSettings);
    _app.artwork.addListener(_onArtwork);
    _app.library.addListener(_groupSongs);
    _groupSongs();
  }

  @override
  void dispose() {
    _recolor?.cancel();
    _grouping?.cancel();
    _app.library.removeListener(_groupSongs);
    _app.artwork.removeListener(_onArtwork);
    _app.settings.removeListener(_onSettings);
    super.dispose();
  }

  /// Settings change with every step of the volume, which must not rebuild the themes.
  void _onSettings() {
    if (_currentLooks != _looks) setState(() => _looks = _currentLooks);
  }

  /// Groups the songs ahead of the first visit to a section, since spelling every name takes longer than a frame.
  void _groupSongs() {
    final library = _app.library;
    // Each part of a first scan would undo the work
    if (library.scanning) return;
    final groups = [
      () => library.artists,
      () => library.albums,
      () => library.genres,
      () => library.folders,
    ].iterator;
    _grouping?.cancel();
    _grouping = Timer.periodic(const Duration(milliseconds: 300), (timer) {
      groups.moveNext() ? groups.current() : timer.cancel();
    });
  }

  /// New colors rebuild every widget, which takes longer than a frame, so they wait until the covers have come to rest.
  void _onArtwork() {
    if (identical(_app.artwork.colors, _colors)) return;
    _recolor?.cancel();
    _recolor = Timer(const Duration(milliseconds: 450), () {
      setState(() => _colors = _app.artwork.colors);
    });
  }

  @override
  Widget build(BuildContext context) => AppScope(
    app: _app,
    child: Builder(
      builder: (context) {
        final (language, theme, coverColors, pureBlack) = _looks;
        final colors = coverColors ? _colors : null;
        return MaterialApp(
          title: 'Nazuna',
          debugShowCheckedModeBanner: false,
          locale: language == null ? null : localeFromTag(language),
          supportedLocales: supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: appTheme(colors?.light, Brightness.light),
          darkTheme: appTheme(
            colors?.dark,
            Brightness.dark,
            pureBlack: pureBlack,
          ),
          themeAnimationDuration: const Duration(milliseconds: 500),
          themeMode: switch (theme) {
            ThemeChoice.system => ThemeMode.system,
            ThemeChoice.light => ThemeMode.light,
            ThemeChoice.dark => ThemeMode.dark,
          },
          builder: (_, child) => SystemGestures(child: child!),
          home: _home,
        );
      },
    ),
  );
}

/// The library with the player above it.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.app});

  final App app;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final sheet = SheetController(this, _app.settings);
  final _home = HomeController();
  final _navigator = GlobalKey<NavigatorState>();
  late final _pages = _PageWatcher(_onPages);
  StreamSubscription<String>? _problems;
  StreamSubscription<void>? _opened;
  bool _peeking = false;

  App get _app => widget.app;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_onFocus);
    _onFocus();
    _app.player.addListener(_onPlayer);
    _app.settings.addListener(_leaveHidden);
    _leaveHidden();
    _problems = _app.player.problems.listen((title) {
      if (mounted) showMessage(context, context.l10n.couldNotPlay(title));
    });
    unawaited(_lookForUpdate());
    if (_app.platform case final AndroidPlatform platform) {
      _opened = platform.homeWidget.opened.listen((_) {
        if (_app.player.song != null) sheet.expand();
      });
    }
  }

  Future<void> _lookForUpdate() async {
    if (!_app.settings.checkForUpdates) return;
    final updates = _app.updates;
    await updates.checkDaily();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final inFront = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (!mounted ||
        !inFront ||
        updates.state != UpdateState.available ||
        _app.settings.announcedUpdate == updates.latest) {
      return;
    }
    _app.settings.announcedUpdate = updates.latest;
    final l10n = context.l10n;
    showMessage(
      context,
      l10n.updateAvailable(updates.latest),
      action: SnackBarAction(label: l10n.view, onPressed: openLatestRelease),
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
    _opened?.cancel();
    _app.player.removeListener(_onPlayer);
    _app.settings.removeListener(_leaveHidden);
    sheet.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _app.library.rescanSoon();
      _resendBack();
      unawaited(_lookForUpdate());
    } else {
      _app.player.flush();
    }
  }

  double _keyboard = 0;

  /// Android hides the keyboard on back without taking the focus from the field, which would go on blinking with nothing to type with.
  @override
  void didChangeMetrics() {
    final keyboard = View.of(context).viewInsets.bottom;
    if (keyboard == 0 && _keyboard > 0) {
      if (_field != null) FocusManager.instance.primaryFocus?.unfocus();
    }
    _keyboard = keyboard;
  }

  /// The sheet is gone once nothing is left to play, so it must not keep covering the library.
  void _onPlayer() {
    if (_app.player.song != null || !sheet.isOpen) return;
    sheet
      ..collapse()
      ..open.jump(0);
  }

  void _leaveHidden() {
    final visible = _app.settings.visibleSections;
    if (!visible.contains(_home.section.value)) {
      _home.section.value = visible.first;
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

  void _onPages() {
    if (_pages.depth <= 1 && _home.page.value != null) {
      // Pages may change while the tree builds
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pages.depth <= 1) _home.page.value = null;
      });
    }
  }

  void _back() {
    if (sheet.isOpen) {
      sheet.collapse();
    } else {
      _navigator.currentState!.maybePop();
    }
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

  void _open(Widget page) {
    sheet.collapse();
    _navigator.currentState!.push(
      MaterialPageRoute<void>(
        // A back swipe over the player closes the player, not the page too.
        builder: (_) => ListenableBuilder(
          listenable: sheet,
          builder: (context, child) =>
              PopScope(canPop: !sheet.isOpen, child: child!),
          child: page,
        ),
      ),
    );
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
    if (_app.settings.visibleSections.contains(Section.songs)) {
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

  // --- Keyboard ------------------------------------------------------------

  /// The text that has the focus.
  EditableText? get _field => FocusManager.instance.primaryFocus?.context
      ?.findAncestorWidgetOfExactType<EditableText>();

  bool? _inputMethod;

  void _onFocus() {
    final on = !(_field?.readOnly ?? true);
    if (on == _inputMethod) return;
    _inputMethod = on;
    if (_app.platform case final DesktopPlatform platform) {
      unawaited(platform.setInputMethod(on: on));
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final player = _app.player;
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final typing = _field != null;

    if (key == LogicalKeyboardKey.escape) {
      if (typing) {
        _home.text.text.isEmpty
            ? FocusManager.instance.primaryFocus?.unfocus()
            : _home.clear();
        return KeyEventResult.handled;
      }
      _back();
      return KeyEventResult.handled;
    }
    if (keyboard.isAltPressed || keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }

    VoidCallback? action;
    if (keyboard.isControlPressed) {
      final sections = _app.settings.visibleSections;
      final digit = const [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
        LogicalKeyboardKey.digit6,
      ].indexOf(key);
      if (digit >= 0 && digit < sections.length) {
        action = () => _goTo(sections[digit]);
      } else if (key == LogicalKeyboardKey.keyF) {
        action = _search;
      } else if (_app.platform case final DesktopPlatform platform
          when key == LogicalKeyboardKey.keyQ) {
        action = platform.quit;
      } else if (!typing) {
        action = switch (key) {
          LogicalKeyboardKey.arrowRight => player.next,
          LogicalKeyboardKey.arrowLeft => player.previous,
          LogicalKeyboardKey.arrowUp => () => player.setVolume(
            player.volume + 0.05,
          ),
          LogicalKeyboardKey.arrowDown => () => player.setVolume(
            player.volume - 0.05,
          ),
          _ => null,
        };
      }
    } else if (!typing) {
      void seek(int seconds) =>
          player.seek(player.position + Duration(seconds: seconds));
      final song = player.song;
      action = switch (key) {
        LogicalKeyboardKey.space => player.toggle,
        LogicalKeyboardKey.arrowRight => () => seek(5),
        LogicalKeyboardKey.arrowLeft => () => seek(-5),
        LogicalKeyboardKey.slash => _search,
        LogicalKeyboardKey.keyM => player.toggleMute,
        LogicalKeyboardKey.keyS => () => player.shuffle = !player.queue.shuffle,
        LogicalKeyboardKey.keyR => player.cycleRepeat,
        LogicalKeyboardKey.keyF when song != null =>
          () => _app.collections.toggleFavorite(song),
        LogicalKeyboardKey.keyP when song != null =>
          () => sheet.isOpen ? sheet.collapse() : sheet.expand(),
        LogicalKeyboardKey.keyL when song != null => () => _showPage(
          PlayerPage.lyrics,
        ),
        LogicalKeyboardKey.keyQ when song != null => () => _showPage(
          PlayerPage.queue,
        ),
        _ => null,
      };
    }
    if (action == null) return KeyEventResult.ignored;
    final repeats =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (event is KeyDownEvent || repeats) action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final navigator = NavigatorPopHandler(
      onPopWithResult: (_) => _back(),
      child: Navigator(
        key: _navigator,
        observers: [_pages],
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
        child: FocusScope(
          autofocus: true,
          onKeyEvent: _onKey,
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            // Shows through as the page dims behind the player
            backgroundColor: Theme.of(context).colorScheme.scrim,
            body: AnnotatedRegion(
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
                  _Behind(
                    sheet: sheet,
                    child: AbovePlayer(
                      child: Row(
                        children: [
                          if (desktop)
                            Sidebar(
                              home: _home,
                              onSection: _goTo,
                              onOpen: (id, page) {
                                _navigator.currentState!.popUntil(
                                  (route) => route.isFirst,
                                );
                                _open(page);
                                _home.page.value = id;
                              },
                            )
                          else if (hasRail(context))
                            SectionRail(
                              home: _home,
                              onSection: _goTo,
                              onSettings: () {
                                _navigator.currentState!.popUntil(
                                  (route) => route.isFirst,
                                );
                                _open(const SettingsPage());
                              },
                            ),
                          Expanded(child: navigator),
                        ],
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: _app.player,
                    builder: (context, child) => _app.player.song == null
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
    );
  }
}

/// The library, stepping back as the player comes up over it.
class _Behind extends StatelessWidget {
  const _Behind({required this.sheet, required this.child});

  final SheetController sheet;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return AnimatedBuilder(
      animation: sheet.open,
      child: RepaintBoundary(child: child),
      builder: (context, child) {
        final p = sheet.open.value.clamp(0.0, 1.0);
        final covered = p >= 1;
        final scale = sheet.calm ? 1.0 : 1 - 0.05 * p;
        final center = Offset(media.size.width / 2, media.size.height * 0.4);
        final layout = SheetLayout(
          size: media.size,
          top: media.viewPadding.top,
          bottom: media.viewPadding.bottom,
          open: p,
          page: 0,
        );
        // Where the sheet is in this scaled page, within its round corners.
        Offset inside(Offset at) => center + (at - center) / scale;
        final hidden = Rect.fromPoints(
          inside(layout.sheet.topLeft.translate(1, 32)),
          inside(layout.sheet.bottomRight.translate(-1, -layout.radius)),
        );
        return Visibility.maintain(
          visible: !covered,
          child: ExcludeFocus(
            excluding: sheet.isOpen,
            child: ExcludeSemantics(
              excluding: sheet.isOpen,
              child: IgnorePointer(
                ignoring: sheet.isOpen,
                child: Transform(
                  transform: Matrix4.identity()
                    ..translateByDouble(center.dx, center.dy, 0, 1)
                    ..scaleByDouble(scale, scale, 1, 1)
                    ..translateByDouble(-center.dx, -center.dy, 0, 1),
                  child: Frozen(
                    frozen: p > 0 && p < 1,
                    opacity: 1 - 0.55 * p,
                    hidden: p > 0 && !sheet.calm ? hidden : null,
                    child: child!,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PageWatcher extends NavigatorObserver {
  _PageWatcher(this.onChange);

  final VoidCallback onChange;
  int depth = 0;

  void _add(int by) {
    depth += by;
    onChange();
  }

  @override
  void didPush(Route<Object?> route, Route<Object?>? previousRoute) {
    if (route is PageRoute) _add(1);
  }

  @override
  void didPop(Route<Object?> route, Route<Object?>? previousRoute) {
    if (route is PageRoute) _add(-1);
  }

  @override
  void didRemove(Route<Object?> route, Route<Object?>? previousRoute) {
    if (route is PageRoute) _add(-1);
  }
}
