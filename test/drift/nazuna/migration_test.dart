import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/database.dart';

import 'generated/schema.dart';

void main() {
  const versions = GeneratedHelper.versions;
  for (final from in versions.take(versions.length - 1)) {
    test('a database of version $from becomes one of today', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      final schema = await verifier.schemaAt(from);
      final database = Database(schema.newConnection());
      addTearDown(database.close);
      await verifier.migrateAndValidate(database, versions.last);
    });
  }
}
