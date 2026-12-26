import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/library/song.dart';
import 'package:nazuna/ui/cover_box.dart';
import 'package:nazuna/ui/cover_grid.dart';
import 'package:nazuna/ui/home.dart';
import 'package:nazuna/ui/navigation.dart';
import 'package:nazuna/ui/settings/settings_page.dart';
import 'package:nazuna/ui/shell.dart';
import 'package:nazuna/ui/song_menu.dart';
import 'package:nazuna/ui/song_row.dart';
import 'package:nazuna/ui/tokens.dart';
import 'package:provider/provider.dart';

import '../ui_support.dart';

void main() {
  testApp('search narrows the open section', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.ensureVisible(find.text('Albums'));
    await settle(tester);
    await tester.tap(find.text('Albums').hitTestable());
    await settle(tester);
    final album = find.text('Album').hitTestable();
    expect(album, findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nothing like it');
    await settle(tester);
    expect(album, findsNothing);
    expect(find.byType(SongRow).hitTestable(), findsNothing);
    await tester.enterText(find.byType(TextField), 'albu');
    await settle(tester);
    expect(album, findsOneWidget);
  });

  testApp('a section stays where it was scrolled to', (tester) async {
    await start(tester, const Size(1180, 760), copies: 20);
    double offset() => tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!
        .offset;
    Future<void> go(String section) async {
      await tester.tap(
        find.descendant(of: find.byType(Sidebar), matching: find.text(section)),
      );
      await settle(tester);
    }

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await settle(tester);
    final scrolled = offset();
    expect(scrolled, greaterThan(0));
    await go('Artists');
    expect(offset(), 0);
    await go('Songs');
    expect(offset(), scrolled);

    // What a search finds starts at the top, and leaves the place alone
    await go('Artists');
    await tester.enterText(find.byType(TextField), 'a');
    await settle(tester);
    await go('Songs');
    expect(offset(), 0);
    await tester.enterText(find.byType(TextField), '');
    await settle(tester);
    expect(offset(), scrolled);
  });

  testApp('a tab further away slides in already searched', (tester) async {
    await start(tester, const Size(412, 892));
    Future<void> go(String tab) async {
      await tester.ensureVisible(find.text(tab));
      await settle(tester);
      await tester.tap(find.text(tab).hitTestable());
      await tester.pump();
    }

    await go('Albums');
    await settle(tester);
    expect(find.text('Album'), findsWidgets);
    await go('Songs');
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'nothing like it');
    await settle(tester);
    await go('Albums');
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Album'), findsNothing);
    await settle(tester);
  });

  testApp('hiding the keyboard leaves the search field', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.showKeyboard(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 800);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'search');
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('search'));
  });

  testApp('a mouse drags the pages of a narrow window', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.tap(find.text('Artists').hitTestable());
    await settle(tester);
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(pages.page, 1);
    await tester.dragFrom(
      const Offset(100, 400),
      const Offset(300, 0),
      kind: PointerDeviceKind.mouse,
    );
    await settle(tester);
    expect(pages.page, 0);
  });

  testApp('every section but the playlists can be sorted and laid out', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    final home = tester.widget<HomePage>(find.byType(HomePage)).home;
    for (final section in Section.values) {
      home.section.value = section;
      await settle(tester);
      expect(
        find.byTooltip('Sort and layout'),
        section == Section.playlists ? findsNothing : findsOneWidget,
        reason: section.name,
      );
    }

    home.section.value = Section.genres;
    await settle(tester);
    await tester.tap(find.byTooltip('Sort and layout'));
    await settle(tester);
    await tester.tap(find.text('Number of songs'));
    await settle(tester);
    expect(app.settings.groupSort(Section.genres), GroupSort.songs);
    expect(app.settings.groupSort(Section.artists), GroupSort.name);
    final again = Settings();
    var loaded = false;
    unawaited(
      app.settings.settled.then((_) => again.load()).then((_) => loaded = true),
    );
    await pumpUntil(tester, () => loaded);
    expect(again.groupSort(Section.genres), GroupSort.songs);
    expect(again.groupSort(Section.folders), GroupSort.name);
  });

  testApp('the sort menu switches a section to a grid', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    await tester.pump();
    expect(find.byType(CoverGrid), findsNothing);
    await tester.tap(find.byTooltip('Sort and layout'));
    await settle(tester);
    await tester.tap(find.text('Artist'));
    await settle(tester);
    expect(app.settings.sort, SongSort.artist);
    await tester.tap(find.text('Title'));
    await tester.tap(find.text('Grid'));
    await settle(tester);
    expect(app.settings.sort, SongSort.title);
    await tester.tapAt(const Offset(200, 20));
    await settle(tester);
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
    await settle(tester);
    expect(find.text('Song info'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await settle(tester);
    await tester.longPress(find.byType(CoverTile).first);
    await settle(tester);
    expect(find.text('1 selected'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testApp('scrolling the settings leaves their sliders alone', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings
      ..language = 'en'
      ..shortest = 0;
    await tester.pump();
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await settle(tester);
    await tester.tap(find.text('Library'));
    await settle(tester);
    final slider = find.byType(Slider);
    final finger = await tester.startGesture(
      tester.getCenter(slider) + const Offset(80, 0),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await finger.moveBy(const Offset(0, -40));
    await finger.moveBy(const Offset(0, -40));
    await finger.up();
    await settle(tester);
    expect(app.settings.shortest, 0);
    await tester.drag(slider, const Offset(100, 0));
    await settle(tester);
    expect(app.settings.shortest, greaterThan(0));
  });

  testApp('a window of medium width has a rail', (tester) async {
    await start(tester, const Size(700, 900));
    expect(find.byType(TabBar), findsNothing);
    final rail = find.byType(NavigationRail);
    int? selected() => tester.widget<NavigationRail>(rail).selectedIndex;
    expect(selected(), 0);
    await tester.tap(
      find.descendant(of: rail, matching: find.byTooltip('Settings')),
    );
    await settle(tester);
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.tap(find.descendant(of: rail, matching: find.text('Albums')));
    await settle(tester);
    expect(find.byType(SettingsPage), findsNothing);
    expect(selected(), 2);
    // Turned, the same window keeps its section
    tester.view.physicalSize = const Size(412, 892);
    await settle(tester);
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 2);
  });

  testApp('covers around what a list shows are in memory before it does', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    final context = tester.element(find.byType(HomePage));
    final songs = [
      for (final song in app.library.songs)
        if (song.hasCover) song,
    ];
    ImageProvider cover(Song song) =>
        app.covers.sized(context, song, Sizes.listImage);
    await pumpUntil(tester, () => imageCache.containsKey(cover(songs.last)));
    await settle(tester);
    forgetCovers();
    app.covers.readAround(
      context,
      songs,
      0,
      (song) => song,
      side: Sizes.listImage,
    );
    await pumpUntil(
      tester,
      () =>
          songs.every((song) => imageCache.statusForKey(cover(song)).keepAlive),
    );
  });

  testApp('a song that is gone takes no cover from others in a list', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), copies: 2);
    final [gone, there, ...] = [
      for (final song in app.library.songs)
        if (song.path.endsWith('.mp3')) song,
    ];
    expect(there.cover, gone.cover);
    await tester.runAsync(() => File(gone.path).delete());
    await tester.pumpWidget(
      Provider.value(
        value: app.covers,
        child: MaterialApp(
          home: Column(
            children: [
              // Larger than the thumbnails, so read from the files
              for (final song in [gone, there]) CoverBox(song, size: 200),
            ],
          ),
        ),
      ),
    );
    Finder within(int i, Type type) => find.descendant(
      of: find.byType(CoverBox).at(i),
      matching: find.byType(type),
    );
    await pumpUntil(
      tester,
      () =>
          within(0, Icon).evaluate().isNotEmpty &&
          tester
              .widgetList<RawImage>(within(1, RawImage))
              .any((i) => i.image != null),
    );
  });

  testApp('the handle of a playlist moves it', (tester) async {
    await start(tester, const Size(412, 892));
    app.collections
      ..createPlaylist('One')
      ..createPlaylist('Two');
    await tester.pump();
    await tester.ensureVisible(find.text('Playlists'));
    await settle(tester);
    await tester.tap(find.text('Playlists'));
    await settle(tester);
    await dragHandle(tester, const [Offset(0, 110)]);
    expect([for (final p in app.collections.playlists) p.name], ['Two', 'One']);
  });

  testApp('tells of a new version once the app is back in front', (
    tester,
  ) async {
    final message = find.text('Version 0.1.1 is available');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await start(tester, const Size(412, 892), latest: '0.1.1');
    await settle(tester);
    expect(message, findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(message, findsOneWidget);
  });

  testApp('tells of a new version once', (tester) async {
    await start(tester, const Size(412, 892), latest: '0.1.1');
    await settle(tester);
    expect(find.text('Version 0.1.1 is available'), findsOneWidget);
    await tester.drag(
      find.text('Version 0.1.1 is available'),
      const Offset(0, 200),
    );
    await settle(tester);
    expect(find.text('Version 0.1.1 is available'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MultiProvider(providers: app.providers, child: const NazunaApp()),
    );
    await settle(tester);
    expect(find.text('Version 0.1.1 is available'), findsNothing);
  });
}
