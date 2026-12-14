import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';

/// Create or edit an item: title, the category's template fields, tags and
/// notes. Pass [item] to edit an existing one.
class ItemEditorScreen extends ConsumerStatefulWidget {
  const ItemEditorScreen({super.key, required this.category, this.item});

  final DocCategory category;
  final Item? item;

  @override
  ConsumerState<ItemEditorScreen> createState() => _ItemEditorScreenState();
}

class _ItemEditorScreenState extends ConsumerState<ItemEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _tags;
  late final TextEditingController _notes;
  late final Map<String, TextEditingController> _fields;
  bool _saving = false;

  bool get _isNew => widget.item == null;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _title = TextEditingController(text: item?.title ?? '');
    _tags = TextEditingController(text: item?.tags.join(', ') ?? '');
    _notes = TextEditingController(text: item?.notes ?? '');
    _fields = {
      for (final f in widget.category.fieldDefinitions)
        f.key: TextEditingController(text: item?.fieldValues[f.key] ?? ''),
    };
  }

  @override
  void dispose() {
    for (final c in [_title, _tags, _notes, ..._fields.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = ref.read(repositoryProvider);
    final values = {
      for (final e in _fields.entries)
        if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
    };
    final tags = _tags.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
    if (_isNew) {
      await repo.createItem(
        categoryId: widget.category.id,
        title: _title.text.trim(),
        fieldValues: values,
        tags: tags,
        notes: _notes.text.trim(),
      );
    } else {
      await repo.updateItem(
        widget.item!.id,
        title: _title.text.trim(),
        fieldValues: values,
        tags: tags,
        notes: _notes.text.trim(),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New item' : 'Edit item'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: const Text('Save'),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _title,
              autofocus: _isNew,
              decoration: const InputDecoration(labelText: 'Title'),
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Title is required' : null,
            ),
            for (final f in widget.category.fieldDefinitions)
              TextFormField(
                controller: _fields[f.key],
                decoration: InputDecoration(labelText: f.label),
                textInputAction: TextInputAction.next,
              ),
            TextFormField(
              controller: _tags,
              decoration: const InputDecoration(
                labelText: 'Tags',
                helperText: 'Separate with commas',
              ),
            ),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes'),
              minLines: 3,
              maxLines: 8,
            ),
          ],
        ),
      ),
    );
  }
}
