import 'package:material_ui/material_ui.dart';

import '../features/categories/home_screen.dart';

class DocCacheApp extends StatelessWidget {
  const DocCacheApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2E6B5E);
    return MaterialApp(
      title: 'DocCache',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      ),
      darkTheme: ThemeData(
        colorScheme:
            ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
      ),
      home: const HomeScreen(),
    );
  }
}
