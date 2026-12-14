import 'dart:io';

import 'package:path/path.dart' as p;

/// Owns the on-disk PDF library:
///
/// ```text
/// <root>/<category-id>/<document-id>.pdf
/// <root>/<category-id>/<document-id>.thumb.jpg   (Milestone 2)
/// ```
///
/// The database stores paths *relative* to [root], so the root can move
/// (e.g. into an iOS App Group container in Milestone 3) without rewriting
/// rows.
class FileStore {
  FileStore(this.root);

  /// Absolute path of the library folder.
  final String root;

  String relativePdfPath(String categoryId, String documentId) =>
      p.join(categoryId, '$documentId.pdf');

  String absolutePath(String relativePath) => p.join(root, relativePath);

  /// Copies [sourcePath] into the library and returns the relative path.
  Future<String> importPdf({
    required String sourcePath,
    required String categoryId,
    required String documentId,
  }) async {
    final relative = relativePdfPath(categoryId, documentId);
    final dest = File(absolutePath(relative));
    await dest.parent.create(recursive: true);
    await File(sourcePath).copy(dest.path);
    return relative;
  }

  Future<int> fileSize(String relativePath) =>
      File(absolutePath(relativePath)).length();

  /// Deletes a document's PDF and any sidecar files (thumbnail).
  Future<void> deleteDocumentFiles(String relativePath) async {
    final pdf = File(absolutePath(relativePath));
    final thumb = File(p.setExtension(pdf.path, '.thumb.jpg'));
    for (final f in [pdf, thumb]) {
      if (await f.exists()) await f.delete();
    }
  }
}
