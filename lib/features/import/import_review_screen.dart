import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/icons.dart';
import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../ingestion/metadata_inferrer.dart';
import '../../ingestion/pdf_facts.dart';
import '../../ingestion/pdf_importer.dart';

/// Reads a PDF, then shows everything that could be worked out about it,
/// already filled in. The user checks it, adds what's missing, and saves.
///
/// Pops with the new item's id, or null if the user backs out.
class ImportReviewScreen extends ConsumerStatefulWidget {
  const ImportReviewScreen(
      {super.key, required this.pdf, this.categoryId, this.position});

  final PickedPdf pdf;

  /// Preselects a category instead of inferring one.
  final String? categoryId;

  /// "2 of 3" when several files were picked at once.
  final String? position;

  @override
  ConsumerState<ImportReviewScreen> createState() => _ImportReviewScreenState();
}

class _ImportReviewScreenState extends ConsumerState<ImportReviewScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _tags = TextEditingController();
  final _notes = TextEditingController();
  final _fields = <String, TextEditingController>{};

  PdfFacts? _facts;
  List<DocCategory> _categories = const [];
  DocCategory? _category;
  bool _categoryInferred = false;
  var _suggested = const InferredMetadata();
  String _role = '';
  bool _saving = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    for (final c in [_title, _tags, _notes, ..._fields.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _read() async {
    try {
      final categories = await ref.read(repositoryProvider).watchCategories().first;
      final facts = await ref.read(pdfReaderProvider).read(
            widget.pdf.path,
            fileName: widget.pdf.suggestedName,
            sourceUrl: widget.pdf.sourceUrl,
          );
      if (!mounted) return;
      final preset =
          categories.where((c) => c.id == widget.categoryId).firstOrNull;
      final category = preset ??
          ref.read(metadataInferrerProvider).suggestCategory(facts, categories);
      setState(() {
        _facts = facts;
        _categories = categories;
        _categoryInferred = preset == null && category != null;
        if (category != null) _applyCategory(category);
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = '$e');
    }
  }

  /// Fills the form for [category]. Anything the user has typed is kept; only
  /// blanks and our own earlier suggestions are replaced.
  void _applyCategory(DocCategory category) {
    final previous = _suggested;
    final next = ref.read(metadataInferrerProvider).infer(_facts!, category);

    void fill(TextEditingController c, String was, String now) {
      if (c.text.isEmpty || c.text == was) c.text = now;
    }

    fill(_title, previous.title, next.title);
    for (final f in category.fieldDefinitions) {
      fill(
        _fields.putIfAbsent(f.key, TextEditingController.new),
        previous.fields[f.key] ?? '',
        next.fields[f.key] ?? '',
      );
    }
    _category = category;
    _suggested = next;
    _role = next.role;
  }

  Future<void> _save() async {
    final category = _category;
    if (category == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final id = await ref.read(repositoryProvider).createItemWithDocument(
            categoryId: category.id,
            title: _title.text.trim(),
            fieldValues: {
              for (final f in category.fieldDefinitions)
                if (_fields[f.key]!.text.trim().isNotEmpty)
                  f.key: _fields[f.key]!.text.trim(),
            },
            tags: _tags.text
                .split(',')
                .map((t) => t.trim())
                .where((t) => t.isNotEmpty)
                .toSet()
                .toList(),
            notes: _notes.text.trim(),
            sourcePath: widget.pdf.path,
            displayName: widget.pdf.suggestedName,
            role: _role,
            pageCount: _facts!.pageCount,
            sourceUrl: widget.pdf.sourceUrl,
          );
      if (mounted) Navigator.of(context).pop(id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Couldn't save the PDF: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final facts = _facts;
    return Scaffold(
      appBar: AppBar(
        title: Text(['Add PDF', ?widget.position].join(' · ')),
        actions: [
          TextButton(
            onPressed: _category == null || _saving ? null : _save,
            child: const Text('Save'),
          ),
        ],
      ),
      body: _loadError != null
          ? Center(child: Text("Couldn't read the PDF\n$_loadError"))
          : facts == null
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Reading the PDF…'),
                    ],
                  ),
                )
              : _form(context, facts),
    );
  }

  Widget _form(BuildContext context, PdfFacts facts) {
    final category = _category;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: Text(widget.pdf.suggestedName),
            subtitle: facts.pageCount == 0
                ? null
                : Text(facts.pageCount == 1
                    ? '1 page'
                    : '${facts.pageCount} pages'),
          ),
          if (_problem(facts) case final problem?)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(problem),
              ),
            ),
          const SizedBox(height: 8),
          Text(category == null ? 'What is this?' : 'Category',
              style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final c in _categories)
                ChoiceChip(
                  avatar: Icon(categoryIcon(c.iconName), size: 18),
                  // The tick would be drawn on top of the icon.
                  showCheckmark: false,
                  label: Text(c.name),
                  selected: c.id == category?.id,
                  onSelected: (_) => setState(() {
                    _categoryInferred = false;
                    _applyCategory(c);
                  }),
                ),
            ],
          ),
          if (_categoryInferred) const _Hint(_fromPdf),
          if (category != null) ...[
            _field(_title, 'Title', _suggested.title, required: true),
            for (final f in category.fieldDefinitions)
              _field(_fields[f.key]!, f.label, _suggested.fields[f.key] ?? ''),
            if (category.documentRoles.isNotEmpty)
              DropdownButtonFormField<String>(
                // Rebuild with the new initial value when the category changes.
                key: ValueKey(category.id),
                initialValue: _role.isEmpty ? null : _role,
                decoration: InputDecoration(
                  labelText: 'Document type',
                  helperText: _role.isNotEmpty && _role == _suggested.role
                      ? _fromPdf
                      : null,
                ),
                items: [
                  for (final r in category.documentRoles)
                    DropdownMenuItem(value: r, child: Text(r)),
                ],
                onChanged: (r) => setState(() => _role = r ?? ''),
              ),
            TextFormField(
              controller: _tags,
              decoration: const InputDecoration(
                labelText: 'Tags',
                helperText: 'Optional. Separate with commas',
              ),
            ),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(
                  labelText: 'Notes', helperText: 'Optional'),
              minLines: 1,
              maxLines: 6,
            ),
          ],
        ],
      ),
    );
  }

  static const _fromPdf = 'Filled in from the PDF';

  /// The helper text tells the user which values came from us, and it goes
  /// away once they change one.
  Widget _field(TextEditingController controller, String label, String suggested,
          {bool required = false}) =>
      ListenableBuilder(
        listenable: controller,
        builder: (_, _) => TextFormField(
          controller: controller,
          decoration: InputDecoration(
            labelText: label,
            helperText: suggested.isNotEmpty && controller.text == suggested
                ? _fromPdf
                : controller.text.isEmpty
                    ? 'Not found in the PDF'
                    : null,
          ),
          textInputAction: TextInputAction.next,
          validator: (v) => required && (v == null || v.trim().isEmpty)
              ? '$label is required'
              : null,
        ),
      );

  static String? _problem(PdfFacts facts) {
    if (!facts.isReadable) {
      return "This PDF couldn't be opened, perhaps because it needs a "
          'password. You can still save it, but the details below come only '
          'from its file name.';
    }
    if (!facts.hasText) {
      return 'This PDF looks like a scan, so there is no text to read. '
          'The details below come only from its name and properties.';
    }
    return null;
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall),
      );
}
