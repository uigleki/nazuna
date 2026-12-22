import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/collections.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/playback/player.dart';
import 'package:nazuna/ui/app_scope.dart';
import 'package:nazuna/ui/covers.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/l10n/app_localizations.dart';
import 'package:nazuna/ui/lyrics_view.dart';
import 'package:nazuna/ui/motion.dart';
import 'package:nazuna/ui/pages.dart';
import 'package:nazuna/ui/settings_page.dart';
import 'package:nazuna/ui/shell.dart';
import 'package:nazuna/ui/home.dart';
import 'package:nazuna/ui/selection.dart';
import 'package:nazuna/ui/sleep_sheet.dart';
import 'package:nazuna/ui/song_actions.dart';
import 'package:nazuna/ui/song_list.dart';
import 'package:nazuna/ui/seek_bar.dart';
import 'package:nazuna/ui/tray.dart';

import 'support.dart';

void main() {
  late Directory temp;
  late App app;
  late FakeEngine engine;

  Future<SpringValue> start(WidgetTester tester, Size size) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      temp = Directory.systemTemp.createTempSync('nazuna');
      final music = Directory('${temp.path}/music')..createSync();
      for (final name in ['song.flac', 'song.mp3']) {
        File('test/fixtures/$name').copySync('${music.path}/$name');
      }
      final database = memoryDatabase();
      final settings = Settings();
      final platform = FolderPlatform(settings, music.path);
      final library = Library(database, platform);
      await library.start();
      engine = FakeEngine();
      app = App(
        settings: settings,
        collections: Collections(database),
        library: library,
        player: PlayerController(
          engine: engine,
          library: library,
          settings: settings,
          stats: PlayStats(database),
          database: database,
        ),
        covers: Covers(temp.path),
        platform: platform,
        database: database,
      );
    });
    await tester.pumpWidget(NazunaApp(app: app));
    await app.player.playSongs(app.library.songs);
    await tester.pump(const Duration(seconds: 1));
    return tester.state<ShellState>(find.byType(Shell)).sheet.open;
  }

  Future<void> stop(WidgetTester tester) async {
    await app.player.pause();
    await tester.pumpWidget(const SizedBox());
    // A rescan runs in an isolate, in real time
    while (app.library.scanning) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    app.player.dispose();
    app.library.dispose();
    await tester.pump(const Duration(seconds: 5));
    temp.deleteSync(recursive: true);
  }

  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 8));
    }
  }

  testWidgets('the tray menu follows the player and the language', (
    tester,
  ) async {
    await start(tester, const Size(1180, 760));
    final platform = app.platform as FolderPlatform;
    Tray(app, platform).start();
    List<String> labels() => [for (final item in platform.tray) item.label];
    app.settings.language = 'en';
    expect(labels(), ['Show window', 'Pause', 'Previous', 'Next', 'Quit']);
    platform.onTray(TrayCommand.next);
    await tester.pump();
    expect(app.player.song, app.library.songs.last);
    expect(platform.tray[3].enabled, isFalse);
    platform.onTray(TrayCommand.toggle);
    await tester.pump();
    expect(labels()[1], 'Play');
    app.settings.language = 'zh-Hant';
    expect(labels().first, '顯示視窗');
    app.settings.trayIcon = false;
    expect(platform.tray, isEmpty);
    app.settings.trayIcon = true;
    expect(platform.tray, hasLength(5));
    await stop(tester);
  });

  testWidgets('closing quits, unless it is set to keep the tray icon', (
    tester,
  ) async {
    await start(tester, const Size(1180, 760));
    final platform = app.platform as DesktopPlatform;
    const channel = MethodChannel('nazuna/platform');
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      return null;
    });
    Future<String> close() async {
      calls.clear();
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('closing')),
        (_) {},
      );
      return calls.single;
    }

    app.player.play();
    expect(await close(), 'quit');
    app.settings.closeToTray = true;
    expect(await close(), 'hide');
    app.settings.trayIcon = false;
    expect(await close(), 'quit');

    platform.beforeQuit = () async => throw const FileSystemException();
    calls.clear();
    await expectLater(platform.quit(), throwsA(isA<FileSystemException>()));
    expect(calls, ['quit'], reason: 'saving failed');
    platform.beforeQuit = () async {};

    calls.clear();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(calls, ['quit']);
    await stop(tester);
  });

  testWidgets('leaves the focus to the tray menu, and takes keys again after', (
    tester,
  ) async {
    await start(tester, const Size(1180, 760));
    void focus(ViewFocusState state) => tester.binding.handleViewFocusChanged(
      ViewFocusEvent(
        viewId: tester.view.viewId,
        state: state,
        direction: ViewFocusDirection.undefined,
      ),
    );
    Future<void> mutes(String when) async {
      final volume = app.player.volume;
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      expect(app.player.volume, isNot(volume), reason: when);
    }

    await mutes('at the start');
    focus(ViewFocusState.unfocused);
    await tester.pump();
    final manager = FocusManager.instance;
    expect(manager.primaryFocus, manager.rootScope);
    focus(ViewFocusState.focused);
    await tester.pump();
    await mutes('back in the window');

    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await mutes('after leaving the search');
    await stop(tester);
  });

  testWidgets('the wheel over the volume bar changes the volume', (
    tester,
  ) async {
    await start(tester, const Size(1180, 760));
    app.player.setVolume(0.5);
    await tester.pump();
    final pointer = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(find.byType(Slider).first));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
    expect(app.player.volume, 0.4);
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
    expect(app.player.volume, 0.5);
    for (var i = 0; i < 10; i++) {
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 50)));
    }
    expect(app.player.volume, 0);
    await stop(tester);
  });

  testWidgets('a grab halfway through opening carries on from there', (
    tester,
  ) async {
    final open = await start(tester, const Size(412, 892));
    await tester.tapAt(const Offset(150, 850));
    await frames(tester, 14);
    final caught = open.value;
    expect(caught, inExclusiveRange(0.2, 0.9));
    expect(open.velocity, greaterThan(0));

    final finger = await tester.startGesture(const Offset(200, 600));
    await frames(tester, 10);
    expect(open.value, closeTo(caught, 0.02), reason: 'held still');

    // Past the distance that tells a drag from a tap
    await finger.moveBy(const Offset(0, kTouchSlop + 1));
    final from = open.value;
    await finger.moveBy(const Offset(0, 82));
    await tester.pump();
    final travel = 892 - 64 - 10;
    expect(open.value, closeTo(from - 82 / travel, 0.001), reason: '1:1');
    await finger.cancel();
    await stop(tester);
  });

  testWidgets('reversing mid-flight keeps position and velocity', (
    tester,
  ) async {
    final open = await start(tester, const Size(412, 892));
    final shell = tester.state<ShellState>(find.byType(Shell));
    shell.sheet.expand();
    await frames(tester, 12);
    final (value, velocity) = (open.value, open.velocity);
    expect(velocity, greaterThan(1));
    shell.sheet.collapse();
    expect(open.value, value);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(open.velocity, closeTo(velocity, velocity * 0.25));
    expect(open.value, greaterThan(value), reason: 'still carried upward');
    await tester.pump(const Duration(seconds: 2));
    await frames(tester, 5);
    expect(open.value, 0);
    await stop(tester);
  });

  testWidgets('a release carries the speed of the finger', (tester) async {
    final open = await start(tester, const Size(412, 892));
    await tester.flingFrom(const Offset(150, 850), const Offset(0, -120), 2000);
    expect(open.velocity, closeTo(2000 / (892 - 74), 0.5));
    expect(open.target, 1);
    await tester.pump(const Duration(seconds: 2));
    await stop(tester);
  });

  // As some Android skins send it: a back press of its own ends the swipe, and then the swipe is cancelled.
  Future<void> pressedMidSwipe(WidgetTester tester) async {
    final back = backGesture(tester);
    await back('startBackGesture', 0);
    await back('updateBackGestureProgress', 0.4);
    await tester.pump(const Duration(milliseconds: 100));
    await back('startBackGesture', 0, true);
    await back('commitBackGesture');
    await back('updateBackGestureProgress', 0.2);
    await back('cancelBackGesture');
    await frames(tester, 250);
  }

  testWidgets('a back press in the middle of a swipe closes the player', (
    tester,
  ) async {
    final open = await start(tester, const Size(412, 892));
    tester.state<ShellState>(find.byType(Shell)).sheet.expand();
    await frames(tester, 250);
    await pressedMidSwipe(tester);
    expect(open.value, 0);
    await stop(tester);
  });

  testWidgets('a back press in the middle of a swipe leaves a page usable', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await frames(tester, 250);
    expect(find.byType(SettingsPage), findsOneWidget);
    await pressedMidSwipe(tester);
    expect(find.byType(SettingsPage), findsNothing);
    final pages = tester.state<NavigatorState>(find.byType(Navigator).last);
    expect(pages.userGestureInProgress, isFalse);
    await stop(tester);
  });

  testWidgets('back goes to what is open, and else to Android', (tester) async {
    bool? handled;
    var left = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
          handled = call.arguments as bool;
        } else if (call.method == 'SystemNavigator.pop') {
          left = true;
        }
        return null;
      },
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final open = await start(tester, const Size(412, 892));
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await frames(tester, 250);
    }

    Future<void> pick() async {
      await tester.longPress(find.byType(SongRow).last);
      await frames(tester, 250);
      expect(SongSelection.picking.value, isTrue);
      expect(handled, isTrue);
    }

    expect(handled, isNot(isTrue));

    await pick();
    await back();
    expect(SongSelection.picking.value, isFalse);
    expect(handled, isFalse);

    await tester.tap(find.byIcon(Icons.settings_rounded));
    await frames(tester, 250);
    expect(handled, isTrue);
    handled = null;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(handled, isTrue);
    tester.state<ShellState>(find.byType(Shell)).sheet.expand();
    await frames(tester, 250);
    await back();
    expect(open.value, 0);
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(handled, isTrue);
    await back();
    expect(find.byType(SettingsPage), findsNothing);
    expect(handled, isFalse);

    await tester.ensureVisible(find.text('Albums'));
    await frames(tester, 250);
    await tester.tap(find.text('Albums').hitTestable());
    await frames(tester, 250);
    await tester.tap(find.text('Album').hitTestable());
    await frames(tester, 250);
    await pick();
    await back();
    expect(SongSelection.picking.value, isFalse);
    expect(find.byType(GroupPage), findsOneWidget);
    expect(handled, isTrue);
    await back();
    expect(find.byType(GroupPage), findsNothing);

    expect(left, isFalse);
    await back();
    expect(left, isTrue);
    await stop(tester);
  });

  testWidgets('back lets go of picked songs before it ends a search', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    await tester.ensureVisible(find.text('Albums'));
    await frames(tester, 250);
    await tester.tap(find.text('Albums').hitTestable());
    await frames(tester, 250);
    await tester.tap(find.text('Album').hitTestable());
    await frames(tester, 250);
    await tester.tap(find.byIcon(Icons.search_rounded).last);
    await frames(tester, 250);
    final field = find.descendant(
      of: find.byType(GroupPage),
      matching: find.byType(TextField),
    );
    await tester.longPress(find.byType(SongRow).last);
    await frames(tester, 250);
    expect(SongSelection.picking.value, isTrue);

    await tester.binding.handlePopRoute();
    await frames(tester, 250);
    expect(SongSelection.picking.value, isFalse);
    expect(field, findsOneWidget);
    await tester.binding.handlePopRoute();
    await frames(tester, 250);
    expect(field, findsNothing);
    expect(find.byType(GroupPage), findsOneWidget);
    await stop(tester);
  });

  testWidgets('the back gesture previews, cancels, and collapses', (
    tester,
  ) async {
    final open = await start(tester, const Size(412, 892));
    final back = backGesture(tester);
    tester.state<ShellState>(find.byType(Shell)).sheet.expand();
    await frames(tester, 250);
    expect(open.value, 1);

    await back('startBackGesture', 0);
    await back('updateBackGestureProgress', 0.6);
    await frames(tester, 60);
    expect(open.value, inExclusiveRange(0.5, 1));
    await back('cancelBackGesture');
    await frames(tester, 250);
    expect(open.value, 1);

    await back('startBackGesture', 0);
    await back('updateBackGestureProgress', 0.6);
    await back('commitBackGesture');
    await frames(tester, 250);
    expect(open.value, 0);
    await stop(tester);
  });

  testWidgets('emptying the queue brings the library back', (tester) async {
    final open = await start(tester, const Size(412, 892));
    final shell = tester.state<ShellState>(find.byType(Shell));
    shell.sheet.expand();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Artists').hitTestable(), findsNothing);
    while (app.player.queue.items.isNotEmpty) {
      app.player.removeFromQueue(0);
    }
    await tester.pump();
    await tester.pump();
    expect(open.value, 0);
    expect(find.text('Artists').hitTestable(), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a long press on the progress bar seeks on release', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    tester.state<ShellState>(find.byType(Shell)).sheet.expand();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    final jumps = <Duration>[];
    app.player.jumps.listen(jumps.add);
    final bar = find.byType(SeekBar).hitTestable().first;
    final finger = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 300));
    await finger.up();
    await tester.pump();
    expect(jumps, hasLength(1));
    await stop(tester);
  });

  for (final (name, size) in const [
    ('phone', Size(412, 892)),
    ('desktop', Size(1920, 1080)),
  ]) {
    testWidgets('search narrows the open section on a $name', (tester) async {
      await start(tester, size);
      await tester.ensureVisible(find.text('Albums'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Albums').hitTestable());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      final album = find.text('Album').hitTestable();
      expect(album, findsOneWidget);
      await tester.enterText(find.byType(TextField), 'nothing like it');
      await tester.pump(const Duration(seconds: 1));
      expect(album, findsNothing);
      expect(find.byType(SongRow).hitTestable(), findsNothing);
      await tester.enterText(find.byType(TextField), 'albu');
      await tester.pump(const Duration(seconds: 1));
      expect(album, findsOneWidget);
      await stop(tester);
    });
  }

  testWidgets('a long press while picking extends to the song', (tester) async {
    await start(tester, const Size(412, 892));
    final rows = find.byType(SongRow);
    for (final row in [rows.first, rows.at(1), rows.first]) {
      await tester.longPress(row);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('2 selected'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a long press does not pick a song let go of again', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    final rows = find.byType(SongRow);
    await tester.longPress(rows.first);
    await tester.pump(const Duration(seconds: 1));
    for (final row in [rows.at(1), rows.first]) {
      await tester.tap(row);
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.longPress(rows.at(1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 selected'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a picked song is let go of on another page', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.longPress(find.byType(SongRow).first);
    await tester.pump(const Duration(seconds: 1));
    expect(SongSelection.picking.value, isTrue);
    await tester.tap(find.text('Artists').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(SongSelection.picking.value, isFalse);
    final search = tester.widget<IgnorePointer>(
      find
          .ancestor(
            of: find.byType(SearchField),
            matching: find.byType(IgnorePointer),
          )
          .first,
    );
    expect(search.ignoring, isFalse);
    await stop(tester);
  });

  testWidgets('searching a page lets go of the songs picked in it', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    await tester.ensureVisible(find.text('Albums'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Albums').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Album').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.longPress(find.byType(SongRow).first);
    await tester.pump(const Duration(seconds: 1));
    expect(SongSelection.picking.value, isTrue);
    await tester.tap(find.byIcon(Icons.search_rounded).last);
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField).last, 'nothing like it');
    await tester.pump(const Duration(seconds: 1));
    expect(SongSelection.picking.value, isFalse);
    await stop(tester);
  });

  testWidgets('hiding the keyboard leaves the search field', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.showKeyboard(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 800);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'search');
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('search'));
    await stop(tester);
  });

  testWidgets('a mouse drags the pages of a narrow window', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.tap(find.text('Artists').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(pages.page, 1);
    await tester.dragFrom(
      const Offset(100, 400),
      const Offset(300, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(pages.page, 0);
    await stop(tester);
  });

  testWidgets('the sort menu switches a section to a grid', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    await tester.pump();
    expect(find.byType(CoverGrid), findsNothing);
    await tester.tap(find.byTooltip('Sort and layout'));
    await frames(tester, 80);
    await tester.tap(find.text('Artist'));
    await frames(tester, 40);
    expect(app.settings.sort, SongSort.artist);
    await tester.tap(find.text('Title'));
    await tester.tap(find.text('Grid'));
    await frames(tester, 40);
    expect(app.settings.sort, SongSort.title);
    await tester.tapAt(const Offset(200, 20));
    await frames(tester, 80);
    expect(find.byType(CoverGrid), findsOneWidget);
    expect(app.settings.isGrid(Section.songs), isTrue);
    expect(app.settings.isGrid(Section.albums), isFalse);
    await tester.tap(find.byType(CoverTile).last);
    await tester.pump();
    expect(app.player.song, app.library.songs.last);
    await tester.tap(
      find.descendant(
        of: find.byType(CoverTile).first,
        matching: find.byType(SongMenuButton),
      ),
    );
    await frames(tester, 80);
    expect(find.text('Song info'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await frames(tester, 80);
    await tester.longPress(find.byType(CoverTile).first);
    await frames(tester, 40);
    expect(find.text('1 selected'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await stop(tester);
  });

  testWidgets('the lines of lyrics show their times while scrolled by hand', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    final lyrics = Lyrics.parse('[00:01.00]One\n[01:05.00]Two')!;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Material(
          child: LyricsView(
            song: app.library.songs.first,
            lyrics: lyrics,
            player: app.player,
            style: const TextStyle(fontSize: 24),
            plainStyle: const TextStyle(fontSize: 16),
          ),
        ),
      ),
    );
    await frames(tester, 40);
    await tester.drag(find.byType(LyricsView), const Offset(0, -120));
    await frames(tester, 80);
    final flow = find.descendant(
      of: find.byType(LyricsView),
      matching: find.byType(Flow),
    );
    expect(flow, paints..paragraph());
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await frames(tester, 120);
    expect(flow, isNot(paints..paragraph()));
    await stop(tester);
  });

  testWidgets('the sleep timer takes any number of minutes', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    await tester.pump();
    unawaited(showSleepTimer(tester.element(find.byType(TabBar)), app.player));
    await frames(tester, 40);
    await tester.tap(find.byType(Switch));
    expect(app.player.sleepFinishesSong, isTrue);
    await tester.tap(find.text('Custom'));
    await frames(tester, 40);
    await tester.enterText(find.byType(TextField).last, '0');
    await tester.tap(find.text('Start'));
    await frames(tester, 40);
    expect(app.player.sleepAt, isNull);
    await tester.enterText(find.byType(TextField).last, '25');
    await tester.tap(find.text('Start'));
    await frames(tester, 80);
    final left = app.player.sleepAt!.difference(DateTime.now());
    expect(left.inSeconds, closeTo(25 * 60, 5));
    expect(find.text('Custom'), findsNothing);
    app.player.sleepAfterCurrent();
    unawaited(showSleepTimer(tester.element(find.byType(TabBar)), app.player));
    await frames(tester, 40);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    app.player.cancelSleep();
    await stop(tester);
  });

  testWidgets('scrolling the settings leaves their sliders alone', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    app.settings
      ..language = 'en'
      ..shortest = 0;
    await tester.pump();
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await frames(tester, 80);
    await tester.tap(find.text('Library'));
    await frames(tester, 80);
    final slider = find.byType(Slider);
    final finger = await tester.startGesture(
      tester.getCenter(slider) + const Offset(80, 0),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await finger.moveBy(const Offset(0, -40));
    await finger.moveBy(const Offset(0, -40));
    await finger.up();
    await frames(tester, 20);
    expect(app.settings.shortest, 0);
    await tester.drag(slider, const Offset(100, 0));
    await frames(tester, 20);
    expect(app.settings.shortest, greaterThan(0));
    await stop(tester);
  });

  testWidgets('a window of medium width has a rail', (tester) async {
    await start(tester, const Size(700, 900));
    expect(find.byType(TabBar), findsNothing);
    final rail = find.byType(NavigationRail);
    int? selected() => tester.widget<NavigationRail>(rail).selectedIndex;
    expect(selected(), 0);
    await tester.tap(
      find.descendant(of: rail, matching: find.byTooltip('Settings')),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.tap(find.descendant(of: rail, matching: find.text('Albums')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SettingsPage), findsNothing);
    expect(selected(), 2);
    // Turned, the same window keeps its section
    tester.view.physicalSize = const Size(412, 892);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 2);
    await stop(tester);
  });

  for (final mouse in [false, true]) {
    testWidgets('a touch beside the dots of a row menu opens it, '
        '${mouse ? 'with' : 'without'} a mouse', (tester) async {
      if (mouse) {
        final pointer = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await pointer.addPointer(location: const Offset(1, 1));
        addTearDown(pointer.removePointer);
      }
      await start(tester, const Size(1920, 1080));
      final playing = app.player.song;
      final dots = find.descendant(
        of: find.byType(SongRow).at(1),
        matching: find.byIcon(Icons.more_vert_rounded),
      );
      await tester.tapAt(tester.getCenter(dots) + const Offset(0, 18));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Play next'), findsOneWidget);
      expect(app.player.song, playing);
      await stop(tester);
    });
  }

  testWidgets('reduced motion opens without a spring', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final open = await start(tester, const Size(412, 892));
    tester.state<ShellState>(find.byType(Shell)).sheet.expand();
    await frames(tester, 40);
    expect(open.value, 1);
    expect(open.velocity, 0);
    await stop(tester);
  });

  for (final (name, size) in const [
    ('phone', Size(412, 892)),
    ('small phone', Size(320, 568)),
    ('landscape phone', Size(800, 360)),
    ('small window', Size(760, 560)),
    ('desktop', Size(1920, 1080)),
  ]) {
    testWidgets('fits a $name', (tester) async {
      await start(tester, size);
      final shell = tester.state<ShellState>(find.byType(Shell));
      for (final text in ['Artists', 'Albums', 'Folders', 'Playlists']) {
        final tab = find.text(text).first;
        await tester.ensureVisible(tab);
        await tester.tap(tab, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
      }
      shell.sheet.expand();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byTooltip('Queue').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('Queue').hitTestable());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await stop(tester);
    });
  }

  for (final (name, size, guidelines) in [
    (
      'phone',
      const Size(412, 892),
      [androidTapTargetGuideline, labeledTapTargetGuideline],
    ),
    (
      'tablet',
      const Size(700, 900),
      [androidTapTargetGuideline, labeledTapTargetGuideline],
    ),
    // Its targets are dense, for a pointer
    ('desktop', const Size(1180, 760), [labeledTapTargetGuideline]),
  ]) {
    for (final theme in [ThemeChoice.light, ThemeChoice.dark]) {
      testWidgets('is accessible on a $name, ${theme.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        await start(tester, size);
        app.settings.theme = theme;
        // The buttons fade once the theme has
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        final shell = tester.state<ShellState>(find.byType(Shell));
        Future<void> check(String where) async {
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          for (final guideline in [...guidelines, textContrastGuideline]) {
            await expectLater(tester, meetsGuideline(guideline), reason: where);
          }
        }

        for (final text in ['Songs', 'Artists', 'Albums', 'Folders']) {
          final tab = find.text(text).hitTestable().last;
          await tester.tap(tab);
          await check(text);
        }
        shell.sheet.expand();
        await check('player');
        await tester.tap(find.byTooltip('Queue').hitTestable());
        await check('queue');
        shell.sheet.collapse();
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(
          size.width > 1000
              ? find.text('Settings')
              : find.byTooltip('Settings'),
        );
        await check('settings');
        semantics.dispose();
        await stop(tester);
      });
    }
  }
}

Future<void> Function(String method, [double? progress, bool button])
backGesture(WidgetTester tester) =>
    (method, [progress, button = false]) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/backgesture',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(
              method,
              progress == null
                  ? null
                  : {
                      'touchOffset': button ? null : [5.0, 400.0],
                      'progress': progress,
                      'swipeEdge': 0,
                    },
            ),
          ),
          (_) {},
        );
