import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/group_row.dart';

import '../support/app_tester.dart';

void main() {
  testApp('a name with nothing to say about it is in the middle', (
    tester,
    app,
  ) async {
    await app.showPart(
      () => GroupRow(
        leading: const SizedBox(),
        title: 'Album',
        subtitle: '',
        onTap: () {},
      ),
    );
    expect(
      tester.getCenter(find.text('Album')).dy,
      tester.getCenter(find.byType(GroupRow)).dy,
    );
  });
}
