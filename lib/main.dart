import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'state/app_controller.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController()..init();
  runApp(MemoryVocabApp(controller: controller));
}

class MemoryVocabApp extends StatelessWidget {
  const MemoryVocabApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Memory',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildTheme(),
      home: HomeShell(controller: controller),
    );
  }
}
