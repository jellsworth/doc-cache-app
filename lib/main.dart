import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'data/db/database.dart';
import 'data/seed/preset_seeder.dart';
import 'storage/file_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // We use pdfrx's document API (page counts) outside of viewer widgets.
  await pdfrxFlutterInitialize();

  final support = await getApplicationSupportDirectory();
  final libraryDir = Directory(p.join(support.path, 'library'));
  await libraryDir.create(recursive: true);

  final db = AppDatabase.onDevice();
  await PresetSeeder(db)
      .seed(await rootBundle.loadString('assets/presets/categories.json'));

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        fileStoreProvider.overrideWithValue(FileStore(libraryDir.path)),
      ],
      child: const DocCacheApp(),
    ),
  );
}
