import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium;
import 'package:pdfrx/pdfrx.dart';

import 'pdf_facts.dart';

/// Reads the embedded properties and the opening pages of a PDF, entirely on
/// the device.
class PdfReader {
  const PdfReader({this.maxPages = 6});

  /// Covers and "model number" boxes are at the front, so there is no need to
  /// read a 200-page manual end to end before showing the review screen.
  final int maxPages;

  /// Never throws for a bad PDF: a file that can't be opened comes back with
  /// [PdfFacts.isReadable] false, and the user can still file it by hand.
  Future<PdfFacts> read(
    String path, {
    required String fileName,
    String? sourceUrl,
  }) async {
    final PdfDocument doc;
    try {
      doc = await PdfDocument.openFile(path);
    } catch (_) {
      return PdfFacts(
          fileName: fileName, sourceUrl: sourceUrl, isReadable: false);
    }
    try {
      final info = await _readInfo(doc);
      final pages = <PdfPageLines>[];
      for (final page in doc.pages.take(maxPages)) {
        pages.add(await _readPage(page));
      }
      return PdfFacts(
        fileName: fileName,
        sourceUrl: sourceUrl,
        pageCount: doc.pages.length,
        infoTitle: info['Title'] ?? '',
        infoAuthor: info['Author'] ?? '',
        infoSubject: info['Subject'] ?? '',
        infoKeywords: info['Keywords'] ?? '',
        pages: pages,
      );
    } finally {
      await doc.dispose();
    }
  }

  /// pdfrx has no API for the document information entries, so ask PDFium
  /// (the engine underneath it) directly. Missing entries are not fatal.
  Future<Map<String, String>> _readInfo(PdfDocument doc) async {
    try {
      final lib = pdfium.getPdfium(modulePath: Pdfrx.pdfiumModulePath);
      return await doc.useNativeDocumentHandle((address) {
        final handle = pdfium.FPDF_DOCUMENT.fromAddress(address);
        return using((arena) => {
              for (final tag in const ['Title', 'Author', 'Subject', 'Keywords'])
                tag: _metaText(lib, handle, tag, arena),
            });
      });
    } catch (_) {
      return const {};
    }
  }

  static String _metaText(pdfium.PDFium lib, pdfium.FPDF_DOCUMENT handle,
      String tag, Arena arena) {
    final name = tag.toNativeUtf8(allocator: arena).cast<Char>();
    // Called twice, as usual for C: first for the size, then for the text.
    // The result is UTF-16 and its size includes a 2-byte terminator.
    final bytes = lib.FPDF_GetMetaText(handle, name, nullptr, 0);
    if (bytes <= 2) return '';
    final buffer = arena<Uint8>(bytes);
    lib.FPDF_GetMetaText(handle, name, buffer.cast(), bytes);
    return buffer
        .cast<Utf16>()
        .toDartString(length: bytes ~/ 2 - 1)
        .replaceAll('\u0000', '')
        .trim();
  }

  static Future<PdfPageLines> _readPage(PdfPage page) async {
    final PdfPageRawText? raw;
    try {
      raw = await page.loadText();
    } catch (_) {
      return const PdfPageLines([]);
    }
    if (raw == null) return const PdfPageLines([]);

    final lines = <PdfLine>[];
    var start = 0;
    final text = raw.fullText;
    for (var i = 0; i <= text.length; i++) {
      if (i < text.length && text[i] != '\n' && text[i] != '\r') continue;
      final line = text.substring(start, i).replaceAll(RegExp(r'\s+'), ' ').trim();
      if (line.isNotEmpty) {
        var height = 0.0;
        for (var c = start; c < i && c < raw.charRects.length; c++) {
          final h = raw.charRects[c].height;
          if (h > height) height = h;
        }
        lines.add(PdfLine(line, height: height));
      }
      start = i + 1;
    }
    return PdfPageLines(lines);
  }
}
