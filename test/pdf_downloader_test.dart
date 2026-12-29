import 'dart:convert';
import 'dart:io';

import 'package:doccache/ingestion/pdf_downloader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('dl_test'));
  tearDown(() => tmp.delete(recursive: true));

  final pdf = utf8.encode('%PDF-1.4 pretend');

  PdfDownloader serving(http.Response Function(http.Request) handler,
          {int maxBytes = 1000}) =>
      PdfDownloader(
          clientFactory: () => MockClient((r) async => handler(r)),
          maxBytes: maxBytes);

  Matcher failsWith(String text) => throwsA(isA<PdfDownloadException>()
      .having((e) => e.message, 'message', contains(text)));

  test('parseUrl accepts what people paste', () {
    expect(PdfDownloader.parseUrl(' example.com/a.pdf ').toString(),
        'https://example.com/a.pdf');
    expect(PdfDownloader.parseUrl('http://example.com/a.pdf')!.scheme, 'http');
    for (final bad in ['', 'dishwasher', 'two words.com', 'file:///etc/x.y']) {
      expect(PdfDownloader.parseUrl(bad), isNull, reason: bad);
    }
  });

  test('saves the PDF and names it from the link', () async {
    final got = await serving((_) => http.Response.bytes(pdf, 200)).download(
        Uri.parse('https://example.com/docs/My%20Manual.pdf?v=2'),
        tempDir: tmp);
    expect(File(got.path).readAsBytesSync(), pdf);
    expect(got.suggestedName, 'My Manual');
    expect(got.sourceUrl, 'https://example.com/docs/My%20Manual.pdf?v=2');
  });

  test('prefers the name the server gives, without any folders', () async {
    final got = await serving((_) => http.Response.bytes(pdf, 200, headers: {
          'content-disposition': 'attachment; filename="../../SHPM65.pdf"',
        })).download(Uri.parse('https://example.com/get?id=9'), tempDir: tmp);
    expect(got.suggestedName, 'SHPM65');
  });

  test('explains web pages, errors and oversize files, leaving no file behind',
      () async {
    final url = Uri.parse('https://example.com/a.pdf');
    await expectLater(
        // Mislabelled as a PDF: the content is what counts.
        serving((_) => http.Response('<html></html>', 200,
                headers: {'content-type': 'application/pdf'}))
            .download(url, tempDir: tmp),
        failsWith('web page, not a PDF'));
    await expectLater(
        serving((_) => http.Response('', 404)).download(url, tempDir: tmp),
        failsWith('no file at that link'));
    await expectLater(
        serving((_) => http.Response.bytes(pdf, 200), maxBytes: 5)
            .download(url, tempDir: tmp),
        failsWith('larger than'));
    expect(tmp.listSync(), isEmpty);
  });
}
