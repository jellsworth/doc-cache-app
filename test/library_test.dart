import 'dart:io';

import 'package:doccache/data/db/database.dart';
import 'package:doccache/data/repositories/library_repository.dart';
import 'package:doccache/data/seed/preset_seeder.dart';
import 'package:doccache/storage/file_store.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late Directory tmp;
  late LibraryRepository repo;
  final presets = File('assets/presets/categories.json').readAsStringSync();

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    tmp = await Directory.systemTemp.createTemp('doccache_test');
    repo = LibraryRepository(db, FileStore(p.join(tmp.path, 'library')));
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  group('PresetSeeder', () {
    test('seeds built-in categories with their field templates', () async {
      expect(await PresetSeeder(db).seed(presets), 2);
      final cats = await repo.watchCategories().first;
      expect(cats.map((c) => c.name), ['Product Manuals', 'Area Maps']);
      expect(cats.every((c) => c.isBuiltIn), isTrue);
      expect(cats.first.fieldDefinitions.map((f) => f.key),
          ['brand', 'model', 'location', 'type']);
      expect(cats.last.documentRoles, contains('Trail Map'));
    });

    test('is idempotent and keeps user renames', () async {
      await PresetSeeder(db).seed(presets);
      final manuals = (await repo.watchCategories().first).first;
      await (db.update(db.categories)..where((c) => c.id.equals(manuals.id)))
          .write(const CategoriesCompanion(name: Value('Manuals')));

      expect(await PresetSeeder(db).seed(presets), 0);
      final cats = await repo.watchCategories().first;
      expect(cats, hasLength(2));
      expect(cats.first.name, 'Manuals');
    });
  });

  group('LibraryRepository', () {
    late String categoryId;

    setUp(() async {
      await PresetSeeder(db).seed(presets);
      categoryId = (await repo.watchCategories().first).first.id;
    });

    test('creates and updates items with field values and tags', () async {
      final id = await repo.createItem(
        categoryId: categoryId,
        title: 'Dishwasher',
        fieldValues: {'brand': 'Bosch', 'location': 'Kitchen'},
        tags: ['appliance'],
      );
      await repo.updateItem(id, isPinned: true);
      final item = (await repo.watchItem(id).first)!;
      expect(item.fieldValues['brand'], 'Bosch');
      expect(item.tags, ['appliance']);
      expect(item.isPinned, isTrue);
    });

    test('lists pinned items first, then by title', () async {
      await repo.createItem(categoryId: categoryId, title: 'zebra');
      final b = await repo.createItem(categoryId: categoryId, title: 'Mower');
      await repo.createItem(categoryId: categoryId, title: 'apple');
      await repo.updateItem(b, isPinned: true);
      final titles =
          (await repo.watchItems(categoryId).first).map((i) => i.title);
      expect(titles, ['Mower', 'apple', 'zebra']);
    });

    test('adds a document file and soft-deletes it with its item', () async {
      final itemId =
          await repo.createItem(categoryId: categoryId, title: 'Dishwasher');
      final src = File(p.join(tmp.path, 'manual.pdf'))
        ..writeAsStringSync('%PDF-1.4 fake');
      final docId = await repo.addDocument(
        itemId: itemId,
        categoryId: categoryId,
        sourcePath: src.path,
        displayName: 'manual',
        role: 'Manual',
      );

      final doc = (await repo.getDocument(docId))!;
      expect(doc.relativePath, p.join(categoryId, '$docId.pdf'));
      expect(doc.fileSize, src.lengthSync());
      final stored = File(repo.files.absolutePath(doc.relativePath));
      expect(stored.existsSync(), isTrue);

      await repo.deleteItem(itemId);
      expect(await repo.watchItems(categoryId).first, isEmpty);
      expect(await repo.watchDocuments(itemId).first, isEmpty);
      // Rows are kept (soft delete) so a future sync can propagate them.
      expect((await repo.getDocument(docId))!.deletedAt, isNotNull);
      expect(stored.existsSync(), isFalse);
    });
  });
}
