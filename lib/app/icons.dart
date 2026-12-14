import 'package:material_ui/material_ui.dart';

/// Maps the platform-neutral icon keys stored on categories to Material
/// icons. Keys are strings (not code points) so the database stays readable
/// and portable.
const categoryIcons = <String, IconData>{
  'folder': Icons.folder_outlined,
  'menu_book': Icons.menu_book_outlined,
  'map': Icons.map_outlined,
};

IconData categoryIcon(String key) => categoryIcons[key] ?? Icons.folder_outlined;
