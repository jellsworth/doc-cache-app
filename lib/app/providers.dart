import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/database.dart';
import '../data/repositories/library_repository.dart';
import '../ingestion/metadata_inferrer.dart';
import '../ingestion/pdf_downloader.dart';
import '../ingestion/pdf_importer.dart';
import '../ingestion/pdf_reader.dart';
import '../storage/file_store.dart';

/// Dependency wiring. [databaseProvider] and [fileStoreProvider] are
/// overridden in main() once the on-device paths are known (and in tests with
/// in-memory/temporary versions).
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

final fileStoreProvider = Provider<FileStore>(
  (ref) => throw UnimplementedError('fileStoreProvider must be overridden'),
);

final repositoryProvider = Provider<LibraryRepository>(
  (ref) => LibraryRepository(
    ref.watch(databaseProvider),
    ref.watch(fileStoreProvider),
  ),
);

final pdfImporterProvider = Provider<PdfImporter>((ref) => const PdfImporter());

final pdfDownloaderProvider =
    Provider<PdfDownloader>((ref) => PdfDownloader());

final pdfReaderProvider = Provider<PdfReader>((ref) => const PdfReader());

final metadataInferrerProvider =
    Provider<MetadataInferrer>((ref) => const MetadataInferrer());

// ---- Reactive queries -------------------------------------------------------

final categoriesProvider = StreamProvider<List<DocCategory>>(
  (ref) => ref.watch(repositoryProvider).watchCategories(),
);

final categoryProvider = StreamProvider.family<DocCategory?, String>(
  (ref, id) => ref.watch(repositoryProvider).watchCategory(id),
);

final itemsProvider = StreamProvider.family<List<Item>, String>(
  (ref, categoryId) => ref.watch(repositoryProvider).watchItems(categoryId),
);

final itemProvider = StreamProvider.family<Item?, String>(
  (ref, id) => ref.watch(repositoryProvider).watchItem(id),
);

final documentsProvider = StreamProvider.family<List<Document>, String>(
  (ref, itemId) => ref.watch(repositoryProvider).watchDocuments(itemId),
);
