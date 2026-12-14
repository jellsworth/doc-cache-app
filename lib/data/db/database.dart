import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../models/field_definition.dart';
import 'converters.dart';
import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(tables: [Categories, Items, Documents])
class AppDatabase extends _$AppDatabase {
  /// Takes any executor so tests can pass an in-memory database.
  AppDatabase(super.executor);

  /// The on-device database, stored next to the PDF library in App Support
  /// (not Documents) so it isn't exposed in the iOS Files app.
  factory AppDatabase.onDevice() => AppDatabase(
        driftDatabase(
          name: 'doccache',
          native: DriftNativeOptions(
            databaseDirectory: getApplicationSupportDirectory,
          ),
        ),
      );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
