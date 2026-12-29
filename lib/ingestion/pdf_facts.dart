/// Everything we read out of a PDF before trying to interpret it.
///
/// Plain data with no PDF-engine types, so the inference rules can be unit
/// tested without a real PDF.
class PdfFacts {
  const PdfFacts({
    required this.fileName,
    this.sourceUrl,
    this.pageCount = 0,
    this.isReadable = true,
    this.infoTitle = '',
    this.infoAuthor = '',
    this.infoSubject = '',
    this.infoKeywords = '',
    this.pages = const [],
  });

  /// Original file name without the `.pdf` extension.
  final String fileName;

  /// Where the PDF was downloaded from, if it came from a link.
  final String? sourceUrl;

  final int pageCount;

  /// False when the file couldn't be opened, e.g. it needs a password.
  final bool isReadable;

  // The PDF's own "document information" entries. Often blank or junk.
  final String infoTitle;
  final String infoAuthor;
  final String infoSubject;
  final String infoKeywords;

  /// Text of the first few pages, in page order.
  final List<PdfPageLines> pages;

  /// False for scans, which are pictures of text rather than text.
  bool get hasText => pages.any((p) => p.lines.isNotEmpty);
}

class PdfPageLines {
  const PdfPageLines(this.lines);
  final List<PdfLine> lines;

  String get text => lines.map((l) => l.text).join('\n');
}

/// One line of text and how tall it is on the page. Titles are usually the
/// tallest text on the cover.
class PdfLine {
  const PdfLine(this.text, {this.height = 0});
  final String text;
  final double height;
}
