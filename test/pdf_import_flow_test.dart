import 'dart:io';

import 'package:doccache/app/providers.dart';
import 'package:doccache/data/db/database.dart';
import 'package:doccache/data/repositories/library_repository.dart';
import 'package:doccache/data/seed/preset_seeder.dart';
import 'package:doccache/features/import/import_review_screen.dart';
import 'package:doccache/ingestion/pdf_facts.dart';
import 'package:doccache/ingestion/pdf_importer.dart';
import 'package:doccache/ingestion/pdf_reader.dart';
import 'package:doccache/storage/file_store.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

/// A minimal one-page PDF with a title property and two lines of text.
String _samplePdf() {
  const content = 'BT /F1 36 Tf 72 700 Td (BOSCH DISHWASHER) Tj '
      '/F1 12 Tf 0 -40 Td (Model No. SHPM65Z55N) Tj ET';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R '
        '/Resources << /Font << /F1 5 0 R >> >> >>',
    '<< /Length ${content.length} >>\nstream\n$content\nendstream',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    "<< /Title (Use and Care Manual) /Author (BSH) >>",
  ];
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (final (i, o) in objects.indexed) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n$o\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    out.write('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  out.write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R /Info 6 0 R >>\n'
      'startxref\n$xref\n%%EOF');
  return out.toString();
}

/// Database and file work happens in real time, outside the test's fake clock,
/// so alternate between the two until the screen has caught up.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Stands in for the PDF engine in widget tests.
class _FakeReader extends PdfReader {
  const _FakeReader(this.facts);
  final PdfFacts facts;

  @override
  Future<PdfFacts> read(String path,
          {required String fileName, String? sourceUrl}) async =>
      facts;
}

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('import_test'));
  tearDown(() => tmp.delete(recursive: true));

  group('PdfReader', () {
    setUpAll(() async {
      Pdfrx.cacheDirectoryPath = Directory.systemTemp.path;
      await pdfrxFlutterInitialize();
    });

    test('reads properties, text and text size from a real PDF', () async {
      final file = File(p.join(tmp.path, 'a.pdf'))
        ..writeAsStringSync(_samplePdf());
      final facts = await const PdfReader().read(file.path, fileName: 'a');
      expect(facts.infoTitle, 'Use and Care Manual');
      expect(facts.infoAuthor, 'BSH');
      expect(facts.pageCount, 1);
      final lines = facts.pages.single.lines;
      expect(lines.map((l) => l.text),
          ['BOSCH DISHWASHER', 'Model No. SHPM65Z55N']);
      expect(lines.first.height, greaterThan(lines.last.height * 2));
    });

    test('reports a broken file instead of throwing', () async {
      final file = File(p.join(tmp.path, 'b.pdf'))..writeAsStringSync('nope');
      final facts = await const PdfReader().read(file.path, fileName: 'b');
      expect(facts.isReadable, isFalse);
    });
  });

  group('ImportReviewScreen', () {
    late AppDatabase db;
    late LibraryRepository repo;

    Future<void> open(WidgetTester tester, PdfFacts facts) async {
      db = AppDatabase(NativeDatabase.memory());
      final files = FileStore(p.join(tmp.path, 'library'));
      repo = LibraryRepository(db, files);
      final source = p.join(tmp.path, 'in.pdf');
      await tester.runAsync(() async {
        await PresetSeeder(db)
            .seed(File('assets/presets/categories.json').readAsStringSync());
        await File(source).writeAsString('%PDF-1.4');
      });
      await tester.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          fileStoreProvider.overrideWithValue(files),
          pdfReaderProvider.overrideWithValue(_FakeReader(facts)),
        ],
        child: MaterialApp(
          home: ImportReviewScreen(
            pdf: PickedPdf(
              path: source,
              suggestedName: facts.fileName,
              sourceUrl: 'https://example.com/in.pdf',
            ),
          ),
        ),
      ));
      await _settle(tester);
    }

    const dishwasher = PdfFacts(fileName: 'in', pageCount: 60, pages: [
      PdfPageLines([
        PdfLine("OWNER'S MANUAL", height: 20),
        PdfLine('BOSCH DISHWASHER', height: 30),
        PdfLine('Model No. SHPM65Z55N', height: 10),
      ]),
    ]);

    String text(WidgetTester tester, String label) => tester
        .widget<EditableText>(find.descendant(
            of: find.widgetWithText(TextFormField, label),
            matching: find.byType(EditableText)))
        .controller
        .text;

    testWidgets('arrives filled in and saves without any typing',
        (tester) async {
      await open(tester, dishwasher);
      expect(text(tester, 'Title'), 'Bosch SHPM65Z55N Dishwasher');
      expect(text(tester, 'Brand'), 'Bosch');
      expect(text(tester, 'Location'), '');
      expect(find.text('Not found in the PDF'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await _settle(tester);

      await tester.runAsync(() async {
        final item = (await db.select(db.items).get()).single;
        expect(item.fieldValues,
            {'brand': 'Bosch', 'model': 'SHPM65Z55N', 'type': 'Dishwasher'});
        final doc = (await db.select(db.documents).get()).single;
        expect(doc.role, 'Manual');
        expect(doc.pageCount, 60);
        expect(doc.sourceUrl, 'https://example.com/in.pdf');
        expect(File(repo.files.absolutePath(doc.relativePath)).existsSync(),
            isTrue);
        await db.close();
      });
    });

    testWidgets('switching category keeps what the user typed',
        (tester) async {
      await open(tester, dishwasher);
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Title'), 'Kitchen dishwasher');
      await tester.tap(find.text('Area Maps'));
      await tester.pumpAndSettle();
      expect(text(tester, 'Title'), 'Kitchen dishwasher');
      expect(text(tester, 'Type'), '');
      expect(find.widgetWithText(TextFormField, 'Brand'), findsNothing);
      await tester.runAsync(db.close);
    });

    testWidgets('asks for the category when the PDF gives no clue',
        (tester) async {
      await open(tester, const PdfFacts(fileName: 'scan0001', pageCount: 1));
      expect(find.text('What is this?'), findsOneWidget);
      expect(find.textContaining('looks like a scan'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Title'), findsNothing);
      await tester.tap(find.text('Product Manuals'));
      await tester.pumpAndSettle();
      expect(text(tester, 'Title'), 'scan0001');
      await tester.runAsync(db.close);
    });
  });
}
