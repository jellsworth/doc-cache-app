import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// A PDF the user picked or downloaded, before it is copied into the library.
class PickedPdf {
  const PickedPdf({
    required this.path,
    required this.suggestedName,
    this.sourceUrl,
  });

  /// A temporary copy; whoever finishes the import deletes it.
  final String path;

  /// Original file name, without the extension.
  final String suggestedName;

  /// Set when the PDF came from a link.
  final String? sourceUrl;
}

/// Files importer: the system picker (iOS Files / Android Storage Access
/// Framework), filtered to PDFs.
class PdfImporter {
  const PdfImporter();

  /// Opens the picker. Each chosen file is first copied to a temporary
  /// location: on Android the picker can hand back `content://` URIs with no
  /// file path, so we always go through [XFile.saveTo] to get a real file.
  Future<List<PickedPdf>> pick() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (picked.isEmpty) return const [];
    final tmp = await getTemporaryDirectory();
    final out = <PickedPdf>[];
    for (final (i, f) in picked.indexed) {
      final dest = p.join(
          tmp.path, 'import-${DateTime.now().microsecondsSinceEpoch}-$i.pdf');
      await f.xFile.saveTo(dest);
      out.add(PickedPdf(
        path: dest,
        suggestedName: p.basenameWithoutExtension(f.name),
      ));
    }
    return out;
  }
}
