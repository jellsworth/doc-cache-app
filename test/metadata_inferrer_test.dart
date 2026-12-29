import 'package:doccache/data/db/database.dart';
import 'package:doccache/data/models/field_definition.dart';
import 'package:doccache/ingestion/metadata_inferrer.dart';
import 'package:doccache/ingestion/pdf_facts.dart';
import 'package:flutter_test/flutter_test.dart';

// The cover text below is modelled on real manuals and park maps.

DocCategory _category(String key, List<String> fields, List<String> roles) =>
    DocCategory(
      id: key,
      name: key,
      iconName: 'folder',
      sortOrder: 0,
      isBuiltIn: true,
      presetKey: key,
      fieldDefinitions: [
        for (final (i, f) in fields.indexed)
          FieldDefinition(key: f, label: f, sortOrder: i),
      ],
      documentRoles: roles,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

final manuals = _category('manuals', ['brand', 'model', 'location', 'type'],
    ['Manual', 'Quick Start', 'Parts', 'Warranty', 'Receipt']);
final maps = _category('maps', ['state', 'area_name', 'type'],
    ['Map', 'Trail Map', 'Regulations', 'Brochure']);

PdfFacts _facts(
  String fileName,
  List<(String, double)> cover, {
  String infoTitle = '',
  List<String> page2 = const [],
}) =>
    PdfFacts(
      fileName: fileName,
      pageCount: 10,
      infoTitle: infoTitle,
      pages: [
        PdfPageLines([for (final (t, h) in cover) PdfLine(t, height: h)]),
        if (page2.isNotEmpty)
          PdfPageLines([for (final t in page2) PdfLine(t, height: 8)]),
      ],
    );

void main() {
  const inferrer = MetadataInferrer();
  DocCategory? suggest(PdfFacts f) => inferrer.suggestCategory(f, [manuals, maps]);

  group('manuals', () {
    test('reads brand, model, type and role from a cover', () {
      final facts = _facts(
        'download (3)',
        [
          ("OWNER'S MANUAL", 20),
          ('DISHWASHER', 30),
          ('Read this manual before operating the appliance.', 8),
          ('SKSDW2401S', 12),
          ('www.signaturekitchensuite.com', 8),
          ('MFL69261725', 8),
          ('Rev.02_110818', 8),
        ],
        infoTitle: 'global_main.book.book',
      );
      expect(suggest(facts), manuals);
      final m = inferrer.infer(facts, manuals);
      expect(m.fields, {
        'brand': 'Signature Kitchen Suite',
        'model': 'SKSDW2401S',
        'type': 'Dishwasher',
      });
      expect(m.title, 'Signature Kitchen Suite SKSDW2401S Dishwasher');
      expect(m.role, 'Manual');
    });

    test('lists several labelled models, ignoring the manual number', () {
      final m = inferrer.infer(
          _facts('Technical Manual - 22110313', [
            ('Manual No. 22110313', 10),
            ('Kenmore Elite', 20),
            ('Model Numbers:', 10),
            ('665.12762K310', 10),
            ('665.12772K310', 10),
          ]),
          manuals);
      expect(m.fields['model'], '665.12762K310, 665.12772K310');
      expect(m.fields['brand'], 'Kenmore');
    });

    test('does not mistake ratings, dates or phone numbers for a model', () {
      final m = inferrer.infer(
          _facts('manual', [
            ('ELECTRIC PRESSURE WASHER', 20),
            ('120V 60HZ 400-HZ ISO9001', 10),
            ('1-888-90WORKS', 10),
            ('11/11/15', 10),
          ]),
          manuals);
      expect(m.fields, {'type': 'Pressure Washer'});
    });

    test('brand names that are ordinary words need capitals', () {
      final m = inferrer.infer(
          _facts('manual', [
            ('Keep the ring and the shark fin away from the hose', 10),
            ('ring ring shark', 10),
          ]),
          manuals);
      expect(m.fields.containsKey('brand'), isFalse);
    });

    test('never claims to know where the product is kept', () {
      final m = inferrer.infer(
          _facts('m', [('Location: Kitchen', 10)]), manuals);
      expect(m.fields.containsKey('location'), isFalse);
    });
  });

  group('maps', () {
    test('reads area, type and state', () {
      final facts = _facts('Click-here-Nockamixon-State-Park-Map', [
        ('NOCKAMIXON STATE PARK', 30),
        ('Boat Launch', 6),
        ('1542 Mountain View Drive, Quakertown, PA 18951', 6),
      ]);
      expect(suggest(facts), maps);
      final m = inferrer.infer(facts, maps);
      expect(m.fields, {
        'state': 'Pennsylvania',
        'area_name': 'Nockamixon State Park',
        'type': 'State Park',
      });
      expect(m.title, 'Nockamixon State Park');
      expect(m.role, 'Map');
    });

    test('joins a title that wraps, and prefers it to small labels', () {
      final m = inferrer.infer(
          _facts('map', [
            ('North Cascades', 30),
            ('National Park', 30),
            ('Okanogan National Forest', 6),
          ]),
          maps);
      expect(m.fields['area_name'], 'North Cascades National Park');
    });

    test('West Virginia is not Virginia', () {
      final m = inferrer.infer(
          _facts('x', [('Seneca State Forest, West Virginia', 10)]), maps);
      expect(m.fields['state'], 'West Virginia');
    });

    test('does not pick one park from a regional list', () {
      final m = inferrer.infer(
          _facts('regional', [
            ('Atlanta State Park', 10),
            ('Caddo Lake State Park', 10),
            ('Cooper Lake State Park', 10),
          ]),
          maps);
      expect(m.fields.containsKey('area_name'), isFalse);
    });
  });

  test('a scan falls back to its file name', () {
    const facts = PdfFacts(
        fileName: 'Bosch SHPM65Z55N dishwasher manual', pageCount: 3);
    expect(facts.hasText, isFalse);
    expect(suggest(facts), manuals);
    final m = inferrer.infer(facts, manuals);
    expect(m.title, 'Bosch SHPM65Z55N Dishwasher');
    expect(m.role, 'Manual');
  });

  test('leaves the category open when there is nothing to go on', () {
    const facts = PdfFacts(fileName: 'scan0001', pageCount: 1);
    expect(suggest(facts), isNull);
    expect(inferrer.infer(facts, manuals).fields, isEmpty);
  });
}
