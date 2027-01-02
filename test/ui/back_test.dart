import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/settings/settings_page.dart';
import 'package:nazuna/ui/song_row.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

/// Sends what Android tells of a back gesture, which has no [progress] at its end, and no finger for a [button].
Future<void> _backGesture(
  WidgetTester tester,
  String method, {
  double? progress,
  bool button = false,
}) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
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
  null,
);

/// A back press of its own ends the swipe, and then the swipe is cancelled, as some Android skins send it.
Future<void> _pressMidSwipe(WidgetTester tester) async {
  await _backGesture(tester, 'startBackGesture', progress: 0);
  await _backGesture(tester, 'updateBackGestureProgress', progress: 0.4);
  await tester.pump(const Duration(milliseconds: 100));
  await _backGesture(tester, 'startBackGesture', progress: 0, button: true);
  await _backGesture(tester, 'commitBackGesture');
  await _backGesture(tester, 'updateBackGestureProgress', progress: 0.2);
  await _backGesture(tester, 'cancelBackGesture');
  await tester.pumpAndSettle();
}

void main() {
  final songs = [song('One', album: 'First'), song('Two', album: 'First')];
  final settings = find.byType(SettingsPage);
  final picked = find.text('1 selected');

  Future<void> openAlbum(AppTester app) async {
    await app.openTab('Albums');
    await app.tap(find.text('First'));
  }

  group('back', () {
    testApp('closes the player over an open page', (tester, app) async {
      await app.start(phone, songs: songs);
      await app.tap(find.byTooltip('Settings'));
      await app.openPlayer();
      await app.back();
      expect(closesPlayer, findsNothing);
      expect(settings, findsOneWidget);
    });

    testApp('closes a page', (tester, app) async {
      await app.start(phone, songs: songs);
      await app.tap(find.byTooltip('Settings'));
      await app.back();
      expect(settings, findsNothing);
    });

    testApp('lets go of the songs picked on a page', (tester, app) async {
      await app.start(phone, songs: songs);
      await openAlbum(app);
      await app.longPress(find.byType(SongRow).last);
      await app.back();
      expect(picked.hitTestable(), findsNothing);
      expect(find.text('2 songs · 6:00'), findsOneWidget);
    });

    testApp('lets go of picked songs before it ends a search', (
      tester,
      app,
    ) async {
      await app.start(phone, songs: songs);
      await openAlbum(app);
      await app.tap(find.byTooltip('Search'));
      final field = find.widgetWithText(TextField, 'Search in First');
      await app.longPress(find.byType(SongRow).last);
      await app.back();
      expect(picked.hitTestable(), findsNothing);
      expect(field, findsOneWidget);
      await app.back();
      expect(field, findsNothing);
    });
  });

  group('Android', () {
    /// Whether back is the app's, as it last told Android.
    bool? handled;
    var left = false;

    Future<void> start(WidgetTester tester, AppTester app) async {
      handled = null;
      left = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          switch (call.method) {
            case 'SystemNavigator.setFrameworkHandlesBack':
              handled = call.arguments as bool;
            case 'SystemNavigator.pop':
              left = true;
          }
          return null;
        },
      );
      // The app tells only while it is in front
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await app.start(phone, songs: songs);
    }

    testApp('gets back where there is nothing to close', (tester, app) async {
      await start(tester, app);
      expect(handled, isNot(isTrue));
      await app.back();
      expect(left, isTrue);
    });

    for (final (what, open) in <(String, Future<void> Function(AppTester))>[
      ('an open page', (app) => app.tap(find.byTooltip('Settings'))),
      ('the open player', (app) => app.openPlayer()),
      ('a picked song', (app) => app.longPress(find.byType(SongRow).last)),
    ]) {
      testApp('leaves back to $what until that is gone', (tester, app) async {
        await start(tester, app);
        await open(app);
        expect(handled, isTrue);
        await app.back();
        expect(handled, isFalse);
        expect(left, isFalse);
      });
    }

    testApp('is told again when it may have made a new window', (
      tester,
      app,
    ) async {
      await start(tester, app);
      await app.tap(find.byTooltip('Settings'));
      handled = null;
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(handled, isTrue);
    });
  });

  group('a back swipe over the player', () {
    Future<double> openedAt(WidgetTester tester, AppTester app) async {
      await app.start(phone, songs: songs);
      await app.openPlayer();
      return app.playerTop;
    }

    testApp('previews where it leads', (tester, app) async {
      final open = await openedAt(tester, app);
      await _backGesture(tester, 'startBackGesture', progress: 0);
      await _backGesture(tester, 'updateBackGestureProgress', progress: 0.6);
      await tester.pump();
      expect(app.playerTop, greaterThan(open + 50));
      await _backGesture(tester, 'cancelBackGesture');
    });

    testApp('opens it again when cancelled', (tester, app) async {
      final open = await openedAt(tester, app);
      await _backGesture(tester, 'startBackGesture', progress: 0);
      await _backGesture(tester, 'updateBackGestureProgress', progress: 0.6);
      await _backGesture(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(app.playerTop, open);
    });

    testApp('closes it when carried out', (tester, app) async {
      await openedAt(tester, app);
      await _backGesture(tester, 'startBackGesture', progress: 0);
      await _backGesture(tester, 'updateBackGestureProgress', progress: 0.6);
      await _backGesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      expect(closesPlayer, findsNothing);
    });

    testApp('takes it from where it is on its way', (tester, app) async {
      await app.start(phone, songs: songs);
      await tester.tap(app.miniPlayer);
      await tester.pumpFrames120(14);
      final caught = app.playerTop;
      await _backGesture(tester, 'startBackGesture', progress: 0);
      await _backGesture(tester, 'updateBackGestureProgress', progress: 0.01);
      await tester.pump();
      expect(app.playerTop, closeTo(caught, 20));
      await _backGesture(tester, 'cancelBackGesture');
    });
  });

  group('a back press in the middle of a swipe', () {
    testApp('closes the player', (tester, app) async {
      await app.start(phone, songs: songs);
      await app.openPlayer();
      await _pressMidSwipe(tester);
      expect(closesPlayer, findsNothing);
    });

    testApp('closes a page, and leaves the one below usable', (
      tester,
      app,
    ) async {
      await app.start(phone, songs: songs);
      await app.tap(find.byTooltip('Settings'));
      await _pressMidSwipe(tester);
      expect(settings, findsNothing);
      await app.openTab('Albums');
      expect(find.text('First'), findsOneWidget);
    });
  });
}
