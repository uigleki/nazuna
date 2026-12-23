import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/ui/song_list.dart';
import 'package:nazuna/ui/tray.dart';

import 'support.dart';
import 'ui_support.dart';

void main() {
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

  testWidgets('the input method is on only while a text field has the focus', (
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
}
