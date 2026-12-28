import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/search_field.dart';
import 'package:nazuna/ui/selection.dart';
import 'package:nazuna/ui/song_row.dart';

import '../ui_support.dart';

void main() {
  testApp('a long press that picks a song is felt', (tester) async {
    await start(tester, const Size(412, 892));
    final felt = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        felt.add(call.method);
        return null;
      },
    );
    await tester.longPress(find.byType(SongRow).first);
    await settle(tester);
    expect(felt.where((m) => m == 'HapticFeedback.vibrate'), hasLength(1));
  });

  testApp('a long press while picking extends to the song', (tester) async {
    await start(tester, const Size(412, 892));
    final rows = find.byType(SongRow);
    for (final row in [rows.first, rows.at(1), rows.first]) {
      await tester.longPress(row);
      await settle(tester);
    }
    expect(find.text('2 selected'), findsOneWidget);
  });

  testApp('a long press does not pick a song let go of again', (tester) async {
    await start(tester, const Size(412, 892));
    final rows = find.byType(SongRow);
    await tester.longPress(rows.first);
    await settle(tester);
    for (final row in [rows.at(1), rows.first]) {
      await tester.tap(row);
      await settle(tester);
    }
    await tester.longPress(rows.at(1));
    await settle(tester);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testApp('the last song can be scrolled clear of the selection bar', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), copies: 20);
    await tester.longPress(find.byType(SongRow).first);
    await settle(tester);
    await tester.fling(find.byType(SongRow).at(3), const Offset(0, -600), 5000);
    await settle(tester);
    await settle(tester);
    expect(
      tester.getRect(find.byType(SongRow).last).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('1 selected')).top),
    );
  });

  testApp('a picked song is let go of on another page', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.longPress(find.byType(SongRow).first);
    await settle(tester);
    expect(SongSelection.picking.value, isTrue);
    await tester.tap(find.text('Artists').hitTestable());
    await settle(tester);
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
  });

  testApp('searching a page lets go of the songs picked in it', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.ensureVisible(find.text('Albums'));
    await settle(tester);
    await tester.tap(find.text('Albums').hitTestable());
    await settle(tester);
    await tester.tap(find.text('Album').hitTestable());
    await settle(tester);
    await tester.longPress(find.byType(SongRow).first);
    await settle(tester);
    expect(SongSelection.picking.value, isTrue);
    await tester.tap(find.byIcon(Icons.search_rounded).last);
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'nothing like it');
    await settle(tester);
    expect(SongSelection.picking.value, isFalse);
  });
}
