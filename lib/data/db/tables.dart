import 'package:drift/drift.dart';

import 'converters.dart';

// Sync-ready conventions (see README "Data model"):
// - Client-generated UUID string primary keys.
// - Every row carries updatedAt; deletes are soft (deletedAt) so they can
//   propagate to other devices once sync exists.
// - No unique constraints beyond the primary key.
// - Cascades are done in the repository layer, not in SQL.

/// A silo, e.g. Product Manuals. Named DocCategory in Dart to avoid clashing
/// with Flutter's own `Category` annotation class.
@DataClassName('DocCategory')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withDefault(const Constant(''))();
  TextColumn get iconName => text().withDefault(const Constant('folder'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isBuiltIn => boolean().withDefault(const Constant(false))();

  /// Stable key for built-in presets ("manuals", "maps"); null for user ones.
  TextColumn get presetKey => text().nullable()();
  TextColumn get fieldDefinitions => text()
      .map(const FieldDefinitionListConverter())
      .withDefault(const Constant('[]'))();
  TextColumn get documentRoles => text()
      .map(const StringListConverter())
      .withDefault(const Constant('[]'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// The thing being documented, e.g. a dishwasher or a state park.
class Items extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text().references(Categories, #id)();
  TextColumn get title => text().withDefault(const Constant(''))();

  /// Keyed by FieldDefinition.key.
  TextColumn get fieldValues => text()
      .map(const StringMapConverter())
      .withDefault(const Constant('{}'))();
  TextColumn get tags => text()
      .map(const StringListConverter())
      .withDefault(const Constant('[]'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get lastOpenedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A single PDF attached to an item. The PDF itself lives on disk; see
/// FileStore.
class Documents extends Table {
  TextColumn get id => text()();
  TextColumn get itemId => text().references(Items, #id)();
  TextColumn get displayName => text().withDefault(const Constant(''))();
  TextColumn get role => text().withDefault(const Constant(''))();

  /// Path relative to the library root, e.g. `<category-id>/<doc-id>.pdf`.
  TextColumn get relativePath => text().withDefault(const Constant(''))();
  IntColumn get fileSize => integer().withDefault(const Constant(0))();
  IntColumn get pageCount => integer().withDefault(const Constant(0))();
  TextColumn get sourceUrl => text().nullable()();
  DateTimeColumn get capturedAt => dateTime()();

  /// Viewer state (wired up in Milestone 2). 0-based page; zoom 0 = fit.
  IntColumn get lastPageIndex => integer().withDefault(const Constant(0))();
  RealColumn get lastZoomScale => real().withDefault(const Constant(0))();
  TextColumn get extractedText => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
