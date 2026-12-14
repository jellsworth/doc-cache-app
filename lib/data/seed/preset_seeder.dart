import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../db/database.dart';
import '../models/field_definition.dart';

/// Seeds the built-in categories from `assets/presets/categories.json`.
///
/// Built-ins are ordinary category rows (isBuiltIn = true, presetKey set);
/// nothing else in the app special-cases them. Seeding is idempotent: a
/// preset whose presetKey already exists is skipped, so a user who renames
/// "Product Manuals" keeps their name, and a soft-deleted preset is not
/// resurrected.
class PresetSeeder {
  PresetSeeder(this.db, {Uuid? uuid, DateTime Function()? clock})
      : _uuid = uuid ?? const Uuid(),
        _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final Uuid _uuid;
  final DateTime Function() _clock;

  Future<int> seed(String presetsJson) async {
    final root = jsonDecode(presetsJson) as Map<String, dynamic>;
    final presets = (root['categories'] as List).cast<Map<String, dynamic>>();

    final existingKeys = (await (db.select(db.categories)
              ..where((c) => c.presetKey.isNotNull()))
            .map((c) => c.presetKey!)
            .get())
        .toSet();

    var inserted = 0;
    await db.transaction(() async {
      for (final (index, preset) in presets.indexed) {
        final key = preset['presetKey'] as String;
        if (existingKeys.contains(key)) continue;
        final now = _clock();
        final fields = (preset['fields'] as List)
            .cast<Map<String, dynamic>>()
            .indexed
            .map((e) => FieldDefinition(
                  key: e.$2['key'] as String,
                  label: e.$2['label'] as String,
                  sortOrder: e.$1,
                ))
            .toList();
        await db.into(db.categories).insert(CategoriesCompanion.insert(
              id: _uuid.v4(),
              name: Value(preset['name'] as String),
              iconName: Value(preset['iconName'] as String? ?? 'folder'),
              sortOrder: Value(index),
              isBuiltIn: const Value(true),
              presetKey: Value(key),
              fieldDefinitions: Value(fields),
              documentRoles: Value(
                  (preset['documentRoles'] as List).cast<String>()),
              createdAt: now,
              updatedAt: now,
            ));
        inserted++;
      }
    });
    return inserted;
  }
}
