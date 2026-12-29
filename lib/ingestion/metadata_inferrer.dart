import 'dart:math' as math;

import '../data/db/database.dart';
import 'inference_vocabulary.dart';
import 'pdf_facts.dart';

/// What we worked out about a PDF for one category. Anything we couldn't
/// work out is simply absent; we never fill in a guess with nothing behind it.
class InferredMetadata {
  const InferredMetadata(
      {this.title = '', this.fields = const {}, this.role = ''});

  final String title;

  /// Keyed by FieldDefinition.key.
  final Map<String, String> fields;

  final String role;
}

/// Turns [PdfFacts] into suggested metadata using on-device rules: word
/// lists, patterns such as "Model No. X", and how prominent text is on the
/// cover. Nothing leaves the phone.
///
/// Rules are chosen by field key ("brand", "state", ...), not by category, so
/// a user-defined category that has a "brand" field benefits too.
class MetadataInferrer {
  const MetadataInferrer();

  /// The best-fitting category, or null when the evidence is too thin to say.
  DocCategory? suggestCategory(PdfFacts facts, List<DocCategory> categories) {
    final doc = _Doc(facts);
    final headline = _plain(doc.headline);
    final cover = _plain(doc.shortCoverLines.join('\n'));
    final body = _plain(doc.body);

    DocCategory? best;
    var bestScore = 0, runnerUp = 0;
    for (final c in categories) {
      var score = 0;
      for (final hint in categoryHints[c.presetKey] ?? const <String>[]) {
        final pattern = _word(hint, caseSensitive: false);
        // Naming it in the title or on the cover says more than a mention.
        if (pattern.hasMatch(headline)) {
          score += 3;
        } else if (pattern.hasMatch(cover)) {
          score += 2;
        } else if (pattern.hasMatch(body)) {
          score += 1;
        }
      }
      // Finding the thing itself is stronger evidence than any single hint.
      final keys = c.fieldDefinitions.map((f) => f.key).toSet();
      if (keys.contains('model') && _productType(doc) != null) score += 2;
      if (keys.contains('area_name') && _area(doc) != null) score += 2;
      if (score > bestScore) {
        runnerUp = bestScore;
        bestScore = score;
        best = c;
      } else {
        runnerUp = math.max(runnerUp, score);
      }
    }
    return bestScore >= 3 && bestScore > runnerUp ? best : null;
  }

  InferredMetadata infer(PdfFacts facts, DocCategory category) {
    final doc = _Doc(facts);
    final keys = category.fieldDefinitions.map((f) => f.key).toSet();
    final isPlace = keys.contains('area_name') || keys.contains('state');
    final area = isPlace ? _area(doc) : null;

    final found = <String, String?>{
      'brand': keys.contains('brand') ? _brand(doc) : null,
      'model': keys.contains('model') ? _model(doc) : null,
      'type': isPlace ? area?.type : _productType(doc),
      'state': keys.contains('state') ? _state(doc) : null,
      'area_name': area?.name,
    };
    final fields = {
      for (final e in found.entries)
        if (keys.contains(e.key) && e.value != null) e.key: e.value!,
    };

    return InferredMetadata(
      title: _title(doc, fields),
      fields: fields,
      role: _role(doc, category.documentRoles),
    );
  }

  // ---- Title and role --------------------------------------------------------

  /// An item is the thing, not the paperwork: "Bosch SHPM65 Dishwasher"
  /// rather than "Use and care manual".
  String _title(_Doc doc, Map<String, String> fields) {
    final area = fields['area_name'];
    if (area != null) return area;
    final model = fields['model']?.split(',').first;
    if (fields['brand'] != null || model != null) {
      return [fields['brand'], model, fields['type']].nonNulls.join(' ');
    }
    if (doc.properTitle.isNotEmpty) return doc.properTitle;
    if (fields['type'] case final type?) return type;
    final cover = doc.tallestHeading;
    if (cover != null) return _tidyCase(cover);
    return doc.fileWords;
  }

  String _role(_Doc doc, List<String> roles) {
    // Most telling first. Long lines are prose ("keep your receipt"), so only
    // short cover lines count.
    final places = [
      doc.properTitle,
      doc.fileWords,
      ...doc.shortCoverLines,
    ].map(_plain);
    for (final place in places) {
      for (final e in rolePhrases.entries) {
        if (!roles.contains(e.key)) continue;
        if (e.value.any((p) => _word(p, caseSensitive: false).hasMatch(place))) {
          return e.key;
        }
      }
    }
    return roles.length == 1 ? roles.single : '';
  }

  // ---- Product manuals -------------------------------------------------------

  String? _brand(_Doc doc) {
    final scores = <String, int>{};
    void add(String brand, int points) =>
        scores.update(brand, (s) => s + points, ifAbsent: () => points);

    final webAddresses = RegExp(r'(?:www\.|https?://|@)([a-z0-9.-]+)',
            caseSensitive: false)
        .allMatches('${doc.facts.sourceUrl ?? ''}\n${doc.body}')
        .map((m) => m.group(1)!.toLowerCase())
        .toList();

    for (final brand in knownBrands) {
      final exact = _word(brand);
      final caps = _word(brand.toUpperCase());
      bool seen(String s) => exact.hasMatch(s) || caps.hasMatch(s);

      if (seen(doc.properTitle)) add(brand, 6);
      if (_word(brand, caseSensitive: false).hasMatch(doc.fileWords)) {
        add(brand, 5);
      }
      if (doc.coverLines.any((l) => seen(l.text))) add(brand, 4);
      if (seen(doc.facts.infoAuthor)) add(brand, 3);
      final mentions =
          exact.allMatches(doc.body).length + caps.allMatches(doc.body).length;
      add(brand, math.min(mentions, 3));

      // "www.lg.com", "register.kitchenaid.com", "bosch-home.com"
      final slug = brand.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
      final site = RegExp('(^|\\.)$slug(-[a-z]+)?\\.[a-z]');
      if (webAddresses.any(site.hasMatch)) add(brand, 5);
    }
    return _winner(scores, atLeast: 3);
  }

  String? _model(_Doc doc) {
    final scores = <String, int>{};
    void add(String raw, int points, {required bool labelled}) {
      final token = _cleanModel(raw);
      if (token == null || !_looksLikeModel(token, labelled: labelled)) return;
      scores.update(token, (s) => s + points, ifAbsent: () => points);
    }

    // "Model No. ABC123", "Model Numbers: ABC123, ABC124"
    final label = RegExp(
        r'\bmodels?\b(?:\s+(?:nos?|numbers?|num)\b)?[.:#\s]*'
        r'((?:[A-Z0-9][A-Z0-9*#./-]{2,24}(?:\s*[,/&]\s*|\s+)?){1,12})');
    // The label is matched in any case but the number itself must be capitals.
    final body = doc.body.replaceAllMapped(
        RegExp(r'\b(models?|nos?|numbers?|num)\b', caseSensitive: false),
        (m) => m[0]!.toLowerCase());
    final labelled = {
      for (final m in label.allMatches(body))
        ...m.group(1)!.split(RegExp(r'[\s,&]+')),
    };
    for (final t in labelled) {
      add(t, 5, labelled: true);
    }

    // An all-digit model is only believable without a label when the file
    // name and the cover agree on it.
    final cover = doc.coverLines.map((l) => l.text).join('\n');
    for (final m in RegExp(r'\b\d{5,8}\b').allMatches(doc.fileWords)) {
      final number = m[0]!;
      // "Manual No. 22110313" numbers the paperwork, not the product.
      final publication = RegExp(
          '(?:manual|form|part|publication|document)\\s*(?:no|number|#)\\W*$number',
          caseSensitive: false);
      if (_word(number).hasMatch(cover) && !publication.hasMatch(cover)) {
        add(number, 5, labelled: true);
      }
    }

    void scan(String text, int points, {bool corroborate = false}) {
      final tokens = RegExp(r'(?<![\w.@/-])[A-Z0-9][A-Z0-9*#./-]{3,24}(?![\w@])')
          .allMatches(text)
          .map((m) => m[0]!)
          .toSet();
      for (final t in tokens) {
        if (corroborate &&
            doc.facts.hasText &&
            !doc.body.contains(t.substring(0, math.min(5, t.length)))) {
          continue;
        }
        add(t, points, labelled: false);
      }
    }

    // File names and titles also carry document codes, so the start of the
    // number has to appear in the text too (the start, because covers print
    // families such as "DF587***").
    scan(doc.fileWords.toUpperCase(), 4, corroborate: true);
    scan(doc.properTitle, 4, corroborate: true);
    for (final l in doc.coverLines) {
      scan(l.text, 3);
    }
    for (final page in doc.facts.pages.skip(1).take(2)) {
      scan(page.text, 1);
    }

    if (scores.isEmpty) return null;
    final top = scores.values.reduce(math.max);
    if (top < 3) return null;
    // Manuals often cover a family of models; list the first few.
    return scores.entries
        .where((e) => e.value == top)
        .map((e) => e.key)
        .take(3)
        .join(', ');
  }

  static String? _cleanModel(String raw) {
    final t = raw.replaceAll(RegExp(r'^[./-]+|[./-]+$'), '');
    return t.length < 3 ? null : t;
  }

  static final _notAModel = RegExp(
      // Measurements and ordinals: 120V, 60HZ, 2ND
      r'^\d+(?:[.,/-]\d+)*-?(?:V|KVA|VAC|VDC|W|KW|KWH|HZ|MHZ|GHZ|KG|G|MM|CM|M|A|MA|AMP|PSI|'
      r'BTU|LBS?|OZ|IN|FT|GPM|DB|GAL|L|ML|F|C|PM|AM|ST|ND|RD|TH|X\d+)$'
      // Standards, and publication/part numbers rather than product models
      r'|^(?:ISO|IEC|EN|UL|IP|NFPA|ASTM|ANSI|CSA|FCC|NSF|REV|MFL|PN|ED|VER|V)[.\s-]?\d'
      r'|^W1\d{7}'
      // Names that phones and scanners give files
      r'|^(?:SCAN|IMG|IMAGE|DOC|FILE|PAGE|DSC)[-_]?\d+$'
      // Toll-free numbers: 1-888-90WORKS
      r'|^1-\d{3}-'
      // Dates and years
      r'|^(?:19|20)\d\d(?:[/-].*)?$|^\d{1,2}[/-]\d{1,2}[/-]\d{2,4}$');

  static bool _looksLikeModel(String t, {required bool labelled}) {
    if (_notAModel.hasMatch(t)) return false;
    final digits = RegExp(r'\d').allMatches(t).length;
    final letters = RegExp('[A-Z]').allMatches(t).length;
    // "Models 3-11" is a page range, not a model.
    if (labelled) return digits >= 4 || (digits >= 2 && letters >= 1);
    return digits >= 2 && letters >= 1 && t.length >= 4;
  }

  String? _productType(_Doc doc) {
    final scores = <String, int>{};
    for (final type in productTypes) {
      final pattern = RegExp('\\b${RegExp.escape(type)}(?:e?s)?\\b',
          caseSensitive: false);
      var score = 0;
      if (pattern.hasMatch('${doc.properTitle}\n${doc.fileWords}')) score += 6;
      if (doc.coverLines.any((l) =>
          l.text.split(' ').length <= 8 && pattern.hasMatch(l.text))) {
        score += 5;
      }
      score += math.min(pattern.allMatches(doc.body).length, 5);
      // Prefer "Toaster Oven" to the "Toaster" and "Oven" inside it.
      if (score > 0 && type.contains(' ')) score += 1;
      if (score > 0) scores[type] = score;
    }
    return _winner(scores, atLeast: 3);
  }

  // ---- Area maps -------------------------------------------------------------

  ({String name, String type})? _area(_Doc doc) {
    final types = areaTypes.map(RegExp.escape).join('|');
    // Up to five capitalised words, then a kind of place.
    final titled = RegExp(
        "((?:[A-Z][\\w'.-]*\\s(?:(?:of|the|and|de|la)\\s)*){1,5}?)($types)\\b");
    final caps = RegExp(
        "((?:[A-Z][A-Z'.-]*\\s){1,5}?)(${types.toUpperCase()})\\b");

    final scores = <({String name, String type}), double>{};
    void consider(String text, double score, {double prominence = 1}) {
      final plain = _straighten(text);
      final m = caps.firstMatch(plain) ?? titled.firstMatch(plain);
      if (m == null) return;
      final prefix = _tidyCase(m.group(1)!.trim()).replaceFirst(
          RegExp(r'^(?:(?:The|This|A|Your|Our|Welcome|Visit|Proposed|To|At|In|'
              r'Near|Outside|Inside|Official)(?:\s+|$))+'),
          '');
      // "Texas State Park" and "The Trail" name nothing in particular.
      if (prefix.isEmpty || usStates.containsValue(prefix)) return;
      final type = areaTypes.firstWhere(
          (t) => t.toUpperCase() == m.group(2)!.toUpperCase());
      // In small print, "... Trail" is just one path inside the area.
      if (type == 'Trail' && prominence < 0.7) return;
      final area = (name: '$prefix $type', type: type);
      scores[area] = math.max(scores[area] ?? 0, score);
    }

    consider(doc.properTitle, 9);
    consider(doc.fileWords, 8);
    final tallest =
        doc.coverLines.fold(0.0, (h, l) => math.max(h, l.height));
    for (final (i, line) in doc.coverLines.indexed) {
      final prominence = tallest == 0 ? 0.0 : line.height / tallest;
      final score = 3 + 4 * prominence;
      consider(line.text, score, prominence: prominence);
      // Big titles wrap: "Appalachian / National Scenic Trail".
      final next = doc.coverLines.elementAtOrNull(i + 1);
      if (next != null && (next.height - line.height).abs() <= line.height / 5) {
        consider('${line.text} ${next.text}', score - 0.5,
            prominence: prominence);
      }
    }

    // A regional map names many parks. If none stands out, don't pick one.
    final ranked = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (ranked.isEmpty) return null;
    final top = ranked.first.value;
    if (ranked.where((e) => top - e.value < 0.3).length > 1 ||
        ranked.where((e) => top - e.value < 0.8).length > 3) {
      return null;
    }
    return ranked.first.key;
  }

  String? _state(_Doc doc) {
    final scores = <String, int>{};
    void scan(String text, int points) {
      // Longest first, removing as we go, so that "West Virginia" doesn't
      // also count as "Virginia".
      var rest = _straighten(text);
      final names = usStates.values.toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final name in names) {
        for (final p in [_word(name), _word(name.toUpperCase())]) {
          final n = p.allMatches(rest).length;
          if (n == 0) continue;
          scores.update(name, (s) => s + n * points, ifAbsent: () => n * points);
          rest = rest.replaceAll(p, ' ');
        }
      }
      // "Garrison, NY" or "Quakertown, PA 18951". The lower-case letter stops
      // "TURN LEFT, OR" from reading as Oregon.
      for (final m
          in RegExp(r'(?:[a-z],\s*|,\s*(?=[A-Z]{2}\s+\d{5}))([A-Z]{2})\b')
              .allMatches(text)) {
        final name = usStates[m.group(1)];
        if (name != null) {
          scores.update(name, (s) => s + 2 * points, ifAbsent: () => 2 * points);
        }
      }
    }

    scan(doc.properTitle, 5);
    scan(doc.fileWords, 5);
    scan(doc.body, 1);
    // Something spanning many states, like the Appalachian Trail, has no
    // single right answer.
    final total = scores.values.fold(0, (a, b) => a + b);
    final top = scores.values.fold(0, math.max);
    if (scores.length > 3 && top * 2 < total) return null;
    return _winner(scores, atLeast: 1, allowTie: false);
  }

  // ---- Helpers ---------------------------------------------------------------

  static String? _winner(Map<String, int> scores,
      {required int atLeast, bool allowTie = true}) {
    String? best;
    var top = 0;
    var tied = false;
    scores.forEach((name, score) {
      if (score > top) {
        best = name;
        top = score;
        tied = false;
      } else if (score == top) {
        tied = true;
      }
    });
    if (top < atLeast || (tied && !allowTie)) return null;
    return best;
  }

  /// Whole-word match that also works for names ending in punctuation.
  static RegExp _word(String s, {bool caseSensitive = true}) =>
      RegExp('(?<![A-Za-z0-9])${RegExp.escape(s)}(?![A-Za-z0-9])',
          caseSensitive: caseSensitive);

  static String _straighten(String s) =>
      s.replaceAll(RegExp('[\u2018\u2019]'), "'");

  static String _plain(String s) => _straighten(s).toLowerCase();

  /// "NOCKAMIXON" -> "Nockamixon"; mixed-case text is left alone.
  static String _tidyCase(String s) {
    if (s != s.toUpperCase()) return s;
    return s.toLowerCase().replaceAllMapped(
        RegExp(r"(^|[\s/(-])([a-z])"), (m) => m[1]! + m[2]!.toUpperCase());
  }
}

/// [PdfFacts] with the clean-up that several rules share.
class _Doc {
  _Doc(this.facts)
      : properTitle = _usableTitle(facts.infoTitle),
        fileWords = _words(facts.fileName),
        coverLines = facts.pages.isEmpty ? const [] : facts.pages.first.lines,
        body = facts.pages.map((p) => p.text).join('\n');

  final PdfFacts facts;

  /// The embedded title, or '' if it is blank or junk.
  final String properTitle;

  /// The file name with separators turned back into spaces.
  final String fileWords;

  final List<PdfLine> coverLines;
  final String body;

  String get headline => '$properTitle\n$fileWords';

  /// The most prominent cover line that reads like a heading, not a sentence.
  String? get tallestHeading {
    final headings = coverLines.where((l) =>
        l.text.contains(RegExp('[A-Za-z]{3}')) &&
        !l.text.endsWith('.') &&
        l.text.split(' ').length <= 8 &&
        !l.text.startsWith(RegExp('[^A-Za-z0-9]')) &&
        '('.allMatches(l.text).length == ')'.allMatches(l.text).length);
    final tallest = headings.fold(0.0, (h, l) => math.max(h, l.height));
    // Heights wobble with the letters in a line, so near-ties go to the first.
    final top = headings.where((l) => l.height >= tallest * 0.85);
    // Prefer "Hiking Trails" to a lone place label on a map.
    return (top.where((l) => l.text.contains(' ')).firstOrNull ??
            top.firstOrNull)
        ?.text;
  }

  /// Cover lines short enough to be headings or labels rather than prose.
  Iterable<String> get shortCoverLines => coverLines
      .map((l) => l.text)
      .where((t) => t.split(' ').length <= 6);

  /// Export tools often leave their own working file name in the title:
  /// "global_main.book.book", "Microsoft Word - draft2.doc", "NOCAmap1".
  static String _usableTitle(String raw) {
    final t = raw
        .replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^Microsoft \w+ - ', caseSensitive: false), '')
        .trim();
    if (!t.contains(' ')) return '';
    // Asset codes: "i5C 16175000A36347 2022 Oversea User Manual"
    if (t.contains(RegExp(r'\d{8}'))) return '';
    if (RegExp(r'^untitled|\.(?:docx?|indd|qxd|fm|book|ai|pub|pptx?|xlsx?)$',
            caseSensitive: false)
        .hasMatch(t)) {
      return '';
    }
    return t;
  }

  static String _words(String name) => name
      // Random IDs that download sites put in file names.
      .replaceAll(
          RegExp(r'[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}',
              caseSensitive: false),
          ' ')
      .replaceAll(RegExp(r'[_+\s]+|%20'), ' ')
      // Keep hyphens inside model numbers but split "Nockamixon-State-Park".
      .replaceAll(RegExp(r'(?<=[A-Za-z]{2})-(?=[A-Za-z]{2})'), ' ')
      .replaceAll(RegExp(r'(?<=\b[a-z]{3,})-|-(?=[a-z]{3,}\b)'), ' ')
      .trim();
}
