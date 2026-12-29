import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'pdf_importer.dart';

/// A download problem, worded for the user.
class PdfDownloadException implements Exception {
  const PdfDownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Downloads a PDF from a pasted link to a temporary file.
class PdfDownloader {
  PdfDownloader({
    http.Client Function()? clientFactory,
    this.maxBytes = 300 * 1024 * 1024,
    this.timeout = const Duration(seconds: 30),
  }) : _clientFactory = clientFactory ?? http.Client.new;

  final http.Client Function() _clientFactory;
  final int maxBytes;

  /// How long to wait for the server to respond, and between chunks after.
  final Duration timeout;

  /// Accepts what people actually paste: stray spaces, or no `https://`.
  /// Returns null if it can't be a web address.
  static Uri? parseUrl(String input) {
    var text = input.trim();
    if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
    if (!text.contains('://')) text = 'https://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return null;
    }
    return uri.host.contains('.') ? uri : null;
  }

  Future<PickedPdf> download(Uri url, {required Directory tempDir}) async {
    final client = _clientFactory();
    final file = File(p.join(tempDir.path,
        'download-${DateTime.now().microsecondsSinceEpoch}.pdf'));
    var complete = false;
    try {
      final request = http.Request('GET', url)
        ..headers['Accept'] = 'application/pdf,*/*;q=0.8'
        // Some manufacturer sites refuse the default Dart client name.
        ..headers['User-Agent'] = 'Mozilla/5.0 (compatible; DocCache)';
      final response = await client.send(request).timeout(timeout);
      if (response.statusCode != 200) {
        throw PdfDownloadException(switch (response.statusCode) {
          401 || 403 => 'That site refused the download. It may need you to '
              'sign in. Download the PDF in your browser, then add the file.',
          404 || 410 => 'There is no file at that link any more.',
          final code => 'The site returned an error ($code).',
        });
      }
      if ((response.contentLength ?? 0) > maxBytes) throw _tooBig;

      await _save(response.stream.timeout(timeout), file);
      complete = true;
      return PickedPdf(
        path: file.path,
        suggestedName: _fileName(response, url),
        sourceUrl: url.toString(),
      );
    } on TimeoutException {
      throw const PdfDownloadException(
          'The site took too long to respond. Try again.');
    } on SocketException {
      throw const PdfDownloadException(
          "Couldn't reach that site. Check the link and your connection.");
    } on http.ClientException {
      throw const PdfDownloadException(
          "Couldn't reach that site. Check the link and your connection.");
    } on HandshakeException {
      throw const PdfDownloadException(
          "Couldn't make a secure connection to that site.");
    } finally {
      client.close();
      if (!complete && await file.exists()) await file.delete();
    }
  }

  PdfDownloadException get _tooBig => PdfDownloadException(
      'That file is larger than ${maxBytes ~/ (1024 * 1024)} MB.');

  /// Checks the content rather than trusting the Content-Type header: servers
  /// often mislabel PDFs, and link "previews" are web pages in disguise.
  Future<void> _save(Stream<List<int>> body, File file) async {
    final sink = file.openWrite();
    try {
      final head = <int>[];
      var checked = false;
      var received = 0;
      await for (final chunk in body) {
        received += chunk.length;
        if (received > maxBytes) throw _tooBig;
        sink.add(chunk);
        if (!checked) {
          head.addAll(chunk);
          if (head.length >= 1024) {
            _requirePdf(head);
            checked = true;
          }
        }
      }
      if (!checked) _requirePdf(head);
    } finally {
      await sink.close();
    }
  }

  /// The PDF marker may be preceded by a little junk, within the first 1 KB.
  static void _requirePdf(List<int> head) {
    final start = String.fromCharCodes(head.take(1024));
    if (!start.contains('%PDF-')) {
      throw const PdfDownloadException(
          "That link opens a web page, not a PDF. Open it in your browser, "
          'find the PDF itself, and copy that link.');
    }
  }

  static String _fileName(http.BaseResponse response, Uri url) {
    final disposition = response.headers['content-disposition'] ?? '';
    final encoded = RegExp(r"filename\*\s*=\s*UTF-8''([^;]+)", caseSensitive: false)
        .firstMatch(disposition)
        ?.group(1);
    final plain = RegExp(r'filename\s*=\s*"?([^";]+)"?', caseSensitive: false)
        .firstMatch(disposition)
        ?.group(1);
    var name = '';
    if (encoded != null) {
      try {
        name = Uri.decodeComponent(encoded.trim());
      } on ArgumentError {
        // Malformed header; fall through to the other sources.
      }
    }
    if (name.isEmpty) name = plain?.trim() ?? '';
    if (name.isEmpty) {
      name = url.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => '');
    }
    name = name.split(RegExp(r'[/\\]')).last;
    if (name.toLowerCase().endsWith('.pdf')) {
      name = name.substring(0, name.length - 4);
    }
    return name.isEmpty ? url.host : name;
  }
}
