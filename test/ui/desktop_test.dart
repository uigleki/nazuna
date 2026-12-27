import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/ui/group_page.dart';
import 'package:nazuna/ui/page_opener.dart';
import 'package:nazuna/ui/song_row.dart';
import 'package:nazuna/ui/tray.dart';

import '../support.dart';

import '../ui_support.dart';

void main() {
  testApp('the tray menu follows the player and the language', (tester) async {
    await start(tester, const Size(1180, 760), playing: true);
    final platform = app.platform as FolderPlatform;
    Tray(platform, app.player, app.library, app.settings).start();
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
  });

  testApp('closing quits, unless it is set to keep the tray icon', (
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
  });

  testApp('leaves the focus to the tray menu, and takes keys again after', (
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
  });

  testApp('Escape leaves the search of a page and not that of the home', (
    tester,
  ) async {
    await start(tester, const Size(1180, 760));
    app.settings.language = 'en';
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'song');
    await settle(tester);
    final home = tester.widget<TextField>(find.byType(TextField).first);
    PageOpener.of(tester.element(find.byType(TextField).first))(
      const GroupPage.artist('甲'),
    );
    await settle(tester);
    await tester.tap(find.byTooltip('Search').hitTestable());
    await settle(tester);
    final page = find.byType(TextField).hitTestable();
    await tester.enterText(page, 'x');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(page, findsNothing);
    expect(find.byTooltip('Search').hitTestable(), findsOneWidget);
    expect(home.controller!.text, 'song');
  });

  testApp('the input method is on only while a text field has the focus', (
    tester,
  ) async {
    await start(tester, const Size(1180, 760));
    final platform = app.platform as FolderPlatform;
    expect(platform.inputMethod, isFalse);
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    expect(platform.inputMethod, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(platform.inputMethod, isFalse);
  });

  testApp('with a mouse, a touch beside the dots of a row menu opens it', (
    tester,
  ) async {
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: const Offset(1, 1));
    addTearDown(pointer.removePointer);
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
  });
}
