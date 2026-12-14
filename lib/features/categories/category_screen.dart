import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../items/item_editor_screen.dart';
import '../items/item_screen.dart';

/// One category: its items, pinned first then alphabetical.
/// Pinned/Recent sections, facets and search arrive in Milestone 2.
class CategoryScreen extends ConsumerWidget {
  const CategoryScreen({super.key, required this.categoryId});

  final String categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = ref.watch(categoryProvider(categoryId)).value;
    final items = ref.watch(itemsProvider(categoryId));

    return Scaffold(
      appBar: AppBar(title: Text(category?.name ?? '')),
      floatingActionButton: category == null
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('New item'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ItemEditorScreen(category: category),
              )),
            ),
      body: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load items\n$e')),
        data: (list) => list.isEmpty
            ? const _Empty()
            : ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) =>
                    _ItemTile(item: list[i], category: category),
              ),
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.category});

  final Item item;
  final DocCategory? category;

  @override
  Widget build(BuildContext context) {
    // Subtitle: the first two non-empty field values, e.g. "Bosch · Kitchen".
    final subtitle = (category?.fieldDefinitions ?? const [])
        .map((f) => item.fieldValues[f.key] ?? '')
        .where((v) => v.isNotEmpty)
        .take(2)
        .join(' · ');
    return ListTile(
      leading: item.isPinned ? const Icon(Icons.push_pin, size: 20) : null,
      title: Text(item.title.isEmpty ? 'Untitled' : item.title),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ItemScreen(itemId: item.id),
      )),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Nothing here yet.\nTap "New item" to add one.',
            textAlign: TextAlign.center,
          ),
        ),
      );
}
