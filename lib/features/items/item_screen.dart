import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../import/add_pdf.dart';
import '../viewer/viewer_screen.dart';
import 'item_editor_screen.dart';

/// An item: its fields, tags, notes, and documents.
class ItemScreen extends ConsumerWidget {
  const ItemScreen({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(itemProvider(itemId)).value;
    if (item == null || item.deletedAt != null) {
      return Scaffold(appBar: AppBar());
    }
    final category = ref.watch(categoryProvider(item.categoryId)).value;
    final docs = ref.watch(documentsProvider(itemId)).value ?? const [];
    final repo = ref.read(repositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(item.title),
        actions: [
          IconButton(
            tooltip: item.isPinned ? 'Unpin' : 'Pin',
            icon: Icon(item.isPinned ? Icons.push_pin : Icons.push_pin_outlined),
            onPressed: () => repo.updateItem(item.id, isPinned: !item.isPinned),
          ),
          if (category != null)
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) =>
                    ItemEditorScreen(category: category, item: item),
              )),
            ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'delete' && await _confirmDelete(context, item.title)) {
                await repo.deleteItem(item.id);
                if (context.mounted) Navigator.of(context).pop();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'delete', child: Text('Delete item')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.upload_file),
        label: const Text('Add PDF'),
        onPressed: () => _importPdfs(context, ref, item, category),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          for (final f in category?.fieldDefinitions ?? const [])
            if ((item.fieldValues[f.key] ?? '').isNotEmpty)
              ListTile(
                dense: true,
                title: Text(f.label),
                subtitle: Text(item.fieldValues[f.key]!),
              ),
          if (item.tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Wrap(
                spacing: 8,
                children: [for (final t in item.tags) Chip(label: Text(t))],
              ),
            ),
          if (item.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(item.notes),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('Documents',
                style: Theme.of(context).textTheme.titleMedium),
          ),
          if (docs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No documents yet. Tap "Add PDF".'),
            ),
          for (final d in docs) _DocumentTile(item: item, doc: d),
        ],
      ),
    );
  }

  Future<void> _importPdfs(BuildContext context, WidgetRef ref, Item item,
      DocCategory? category) async {
    final picked = await choosePdfs(context, ref);
    if (picked.isEmpty) return;
    final repo = ref.read(repositoryProvider);
    final reader = ref.read(pdfReaderProvider);
    final inferrer = ref.read(metadataInferrerProvider);
    try {
      for (final pdf in picked) {
        final facts = await reader.read(pdf.path,
            fileName: pdf.suggestedName, sourceUrl: pdf.sourceUrl);
        final role =
            category == null ? '' : inferrer.infer(facts, category).role;
        await repo.addDocument(
          itemId: item.id,
          categoryId: item.categoryId,
          sourcePath: pdf.path,
          displayName: pdf.suggestedName,
          role: role,
          pageCount: facts.pageCount,
          sourceUrl: pdf.sourceUrl,
        );
      }
    } finally {
      await discardPdfs(picked);
    }
  }
}

Future<bool> _confirmDelete(BuildContext context, String what) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "$what"?'),
        content: const Text('Its PDFs will be removed from this device.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    ) ??
    false;

class _DocumentTile extends ConsumerWidget {
  const _DocumentTile({required this.item, required this.doc});

  final Item item;
  final Document doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(repositoryProvider);
    final pages = doc.pageCount > 0 ? '${doc.pageCount} pages' : null;
    return ListTile(
      leading: const Icon(Icons.picture_as_pdf_outlined),
      title: Text(doc.displayName),
      subtitle: Text([doc.role, ?pages].where((s) => s.isNotEmpty).join(' · ')),
      onTap: () {
        repo.markItemOpened(item.id);
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ViewerScreen(document: doc),
        ));
      },
      trailing: PopupMenuButton<String>(
        onSelected: (v) async {
          if (v == 'delete' && await _confirmDelete(context, doc.displayName)) {
            await repo.deleteDocument(doc.id);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'delete', child: Text('Delete document')),
        ],
      ),
    );
  }
}
