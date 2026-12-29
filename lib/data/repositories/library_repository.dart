import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../storage/file_store.dart';
import '../db/database.dart';

/// All reads and writes of categories, items and documents go through here.
///
/// Reads exclude soft-deleted rows. Deletes are soft and cascade in code
/// (item -> its documents), which keeps the door open for sync.
class LibraryRepository {
  LibraryRepository(this.db, this.files, {Uuid? uuid, DateTime Function()? clock})
      : _uuid = uuid ?? const Uuid(),
        _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final FileStore files;
  final Uuid _uuid;
  final DateTime Function() _clock;

  // ---- Categories ----------------------------------------------------------

  Stream<List<DocCategory>> watchCategories() => (db.select(db.categories)
        ..where((c) => c.deletedAt.isNull())
        ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
      .watch();

  Stream<DocCategory?> watchCategory(String id) => (db.select(db.categories)
        ..where((c) => c.id.equals(id)))
      .watchSingleOrNull();

  // ---- Items ---------------------------------------------------------------

  Stream<List<Item>> watchItems(String categoryId) => (db.select(db.items)
        ..where((i) => i.categoryId.equals(categoryId) & i.deletedAt.isNull())
        ..orderBy([
          (i) => OrderingTerm.desc(i.isPinned),
          (i) => OrderingTerm.asc(i.title.collate(Collate.noCase)),
        ]))
      .watch();

  Stream<Item?> watchItem(String id) =>
      (db.select(db.items)..where((i) => i.id.equals(id))).watchSingleOrNull();

  Future<String> createItem({
    required String categoryId,
    required String title,
    Map<String, String> fieldValues = const {},
    List<String> tags = const [],
    String notes = '',
  }) async {
    final id = _uuid.v4();
    final now = _clock();
    await db.into(db.items).insert(ItemsCompanion.insert(
          id: id,
          categoryId: categoryId,
          title: Value(title),
          fieldValues: Value(fieldValues),
          tags: Value(tags),
          notes: Value(notes),
          createdAt: now,
          updatedAt: now,
        ));
    return id;
  }

  Future<void> updateItem(
    String id, {
    String? title,
    Map<String, String>? fieldValues,
    List<String>? tags,
    String? notes,
    bool? isPinned,
  }) =>
      (db.update(db.items)..where((i) => i.id.equals(id))).write(
        ItemsCompanion(
          title: Value.absentIfNull(title),
          fieldValues: Value.absentIfNull(fieldValues),
          tags: Value.absentIfNull(tags),
          notes: Value.absentIfNull(notes),
          isPinned: Value.absentIfNull(isPinned),
          updatedAt: Value(_clock()),
        ),
      );

  Future<void> markItemOpened(String id) =>
      (db.update(db.items)..where((i) => i.id.equals(id)))
          .write(ItemsCompanion(lastOpenedAt: Value(_clock())));

  /// Soft-deletes the item and its documents, and removes the PDF files.
  Future<void> deleteItem(String id) async {
    final docs = await (db.select(db.documents)
          ..where((d) => d.itemId.equals(id) & d.deletedAt.isNull()))
        .get();
    final now = _clock();
    await db.transaction(() async {
      await (db.update(db.documents)..where((d) => d.itemId.equals(id)))
          .write(DocumentsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await (db.update(db.items)..where((i) => i.id.equals(id)))
          .write(ItemsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    });
    for (final d in docs) {
      await files.deleteDocumentFiles(d.relativePath);
    }
  }

  // ---- Documents -----------------------------------------------------------

  Stream<List<Document>> watchDocuments(String itemId) =>
      (db.select(db.documents)
            ..where((d) => d.itemId.equals(itemId) & d.deletedAt.isNull())
            ..orderBy([(d) => OrderingTerm.asc(d.capturedAt)]))
          .watch();

  Future<Document?> getDocument(String id) =>
      (db.select(db.documents)..where((d) => d.id.equals(id))).getSingleOrNull();

  /// Copies a PDF into the library and records it against [itemId].
  Future<String> addDocument({
    required String itemId,
    required String categoryId,
    required String sourcePath,
    required String displayName,
    String role = '',
    int pageCount = 0,
    String? sourceUrl,
  }) async {
    final id = _uuid.v4();
    final relative = await files.importPdf(
      sourcePath: sourcePath,
      categoryId: categoryId,
      documentId: id,
    );
    final size = await files.fileSize(relative);
    final now = _clock();
    await db.into(db.documents).insert(DocumentsCompanion.insert(
          id: id,
          itemId: itemId,
          displayName: Value(displayName),
          role: Value(role),
          relativePath: Value(relative),
          fileSize: Value(size),
          pageCount: Value(pageCount),
          sourceUrl: Value(sourceUrl),
          capturedAt: now,
          updatedAt: now,
        ));
    return id;
  }

  /// Files a newly imported PDF: creates the item and attaches the document.
  /// If the PDF can't be stored, no empty item is left behind.
  Future<String> createItemWithDocument({
    required String categoryId,
    required String title,
    required Map<String, String> fieldValues,
    required String sourcePath,
    required String displayName,
    List<String> tags = const [],
    String notes = '',
    String role = '',
    int pageCount = 0,
    String? sourceUrl,
  }) =>
      db.transaction(() async {
        final itemId = await createItem(
          categoryId: categoryId,
          title: title,
          fieldValues: fieldValues,
          tags: tags,
          notes: notes,
        );
        await addDocument(
          itemId: itemId,
          categoryId: categoryId,
          sourcePath: sourcePath,
          displayName: displayName,
          role: role,
          pageCount: pageCount,
          sourceUrl: sourceUrl,
        );
        return itemId;
      });

  Future<void> updateDocument(String id, {String? displayName, String? role}) =>
      (db.update(db.documents)..where((d) => d.id.equals(id))).write(
        DocumentsCompanion(
          displayName: Value.absentIfNull(displayName),
          role: Value.absentIfNull(role),
          updatedAt: Value(_clock()),
        ),
      );

  Future<void> deleteDocument(String id) async {
    final doc = await getDocument(id);
    if (doc == null) return;
    final now = _clock();
    await (db.update(db.documents)..where((d) => d.id.equals(id)))
        .write(DocumentsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    await files.deleteDocumentFiles(doc.relativePath);
  }
}
