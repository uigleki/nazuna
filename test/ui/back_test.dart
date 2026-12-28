import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/group_page.dart';
import 'package:nazuna/ui/selection.dart';
import 'package:nazuna/ui/settings/settings_page.dart';
import 'package:nazuna/ui/song_row.dart';

import '../ui_support.dart';

void main() {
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
    await settle(tester);
  }

  testApp('a back press in the middle of a swipe closes the player', (
    tester,
  ) async {
    final open = await start(tester, const Size(412, 892));
    shellOf(tester).sheet.expand();
    await settle(tester);
    await pressedMidSwipe(tester);
    expect(open.value, 0);
  });

  testApp('a back swipe takes the player from where it is', (tester) async {
    final open = await start(tester, const Size(412, 892));
    shellOf(tester).sheet.expand();
    await frames(tester, 14);
    final caught = open.value;
    expect(caught, inExclusiveRange(0.2, 0.9));
    final back = backGesture(tester);
    await back('startBackGesture', 0);
    await back('updateBackGestureProgress', 0.01);
    expect(open.value, closeTo(caught, 0.02));
    await back('cancelBackGesture');
    await settle(tester);
    expect(open.value, 1);
  });

  testApp('a back press in the middle of a swipe leaves a page usable', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await settle(tester);
    expect(find.byType(SettingsPage), findsOneWidget);
    await pressedMidSwipe(tester);
    expect(find.byType(SettingsPage), findsNothing);
    final pages = tester.state<NavigatorState>(find.byType(Navigator).last);
    expect(pages.userGestureInProgress, isFalse);
  });

  testApp('back goes to what is open, and else to Android', (tester) async {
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
      await settle(tester);
    }

    Future<void> pick() async {
      await tester.longPress(find.byType(SongRow).last);
      await settle(tester);
      expect(SongSelection.picking.value, isTrue);
      expect(handled, isTrue);
    }

    expect(handled, isNot(isTrue));

    await pick();
    await back();
    expect(SongSelection.picking.value, isFalse);
    expect(handled, isFalse);

    await tester.tap(find.byIcon(Icons.settings_rounded));
    await settle(tester);
    expect(handled, isTrue);
    handled = null;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(handled, isTrue);
    shellOf(tester).sheet.expand();
    await settle(tester);
    await back();
    expect(open.value, 0);
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(handled, isTrue);
    await back();
    expect(find.byType(SettingsPage), findsNothing);
    expect(handled, isFalse);

    await tester.ensureVisible(find.text('Albums'));
    await settle(tester);
    await tester.tap(find.text('Albums').hitTestable());
    await settle(tester);
    await tester.tap(find.text('Album').hitTestable());
    await settle(tester);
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
  });

  testApp('back lets go of picked songs before it ends a search', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    await tester.ensureVisible(find.text('Albums'));
    await settle(tester);
    await tester.tap(find.text('Albums').hitTestable());
    await settle(tester);
    await tester.tap(find.text('Album').hitTestable());
    await settle(tester);
    await tester.tap(find.byIcon(Icons.search_rounded).last);
    await settle(tester);
    final field = find.descendant(
      of: find.byType(GroupPage),
      matching: find.byType(TextField),
    );
    await tester.longPress(find.byType(SongRow).last);
    await settle(tester);
    expect(SongSelection.picking.value, isTrue);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(SongSelection.picking.value, isFalse);
    expect(field, findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(field, findsNothing);
    expect(find.byType(GroupPage), findsOneWidget);
  });

  testApp('the back gesture previews, cancels, and collapses', (tester) async {
    final open = await start(tester, const Size(412, 892));
    final back = backGesture(tester);
    shellOf(tester).sheet.expand();
    await settle(tester);
    expect(open.value, 1);

    await back('startBackGesture', 0);
    await back('updateBackGestureProgress', 0.6);
    await frames(tester, 60);
    expect(open.value, inExclusiveRange(0.5, 1));
    await back('cancelBackGesture');
    await settle(tester);
    expect(open.value, 1);

    await back('startBackGesture', 0);
    await back('updateBackGestureProgress', 0.6);
    await back('commitBackGesture');
    await settle(tester);
    expect(open.value, 0);
  });
}
