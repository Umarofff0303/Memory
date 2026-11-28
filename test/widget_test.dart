import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memory_vocab/data/app_database.dart';
import 'package:memory_vocab/data/seed_data.dart';
import 'package:memory_vocab/main.dart';
import 'package:memory_vocab/services/secure_key_service.dart';
import 'package:memory_vocab/state/app_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _InMemoryKeyService extends SecureKeyService {
  String? _key;

  @override
  Future<String?> getApiKey() async => _key;

  @override
  Future<void> saveApiKey(String apiKey) async {
    _key = apiKey.trim().isEmpty ? null : apiKey.trim();
  }

  @override
  Future<void> deleteApiKey() async {
    _key = null;
  }

  @override
  Future<bool> hasApiKey() async => _key != null && _key!.isNotEmpty;
}

void main() {
  sqfliteFfiInit();

  testWidgets(
      'MemoryVocabApp loads seeded deck, edits/deletes words, flashcards, audio chat, and tabs',
      (WidgetTester tester) async {
    final db = AppDatabase(
      customPath: inMemoryDatabasePath,
      databaseFactoryOverride: databaseFactoryFfi,
    );
    final controller = AppController(
      database: db,
      keyService: _InMemoryKeyService(),
    );

    await tester.pumpWidget(MemoryVocabApp(controller: controller));
    await tester.runAsync(() async {
      await controller.init();
    });
    await tester.pump(const Duration(milliseconds: 200));

    // Verify Memory brand and deck title
    expect(find.text('Memory'), findsOneWidget);
    expect(find.text(SeedData.initialDeckTitle), findsWidgets);

    // Edit first word via its ⋮ menu
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tahrirlash'));
    await tester.pumpAndSettle();
    expect(find.text('So‘zni tahrirlash'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'тестовое_слово');
    await tester.enterText(fields.at(1), 'test_tarjima');
    await tester.pump();
    await tester.ensureVisible(find.text('Yangilash'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yangilash'));
    for (var i = 0; i < 15; i++) {
      await tester.pump();
      if (find.text('So‘zni tahrirlash').evaluate().isEmpty) break;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    await tester.pumpAndSettle();

    expect(find.text('So‘zni tahrirlash'), findsNothing);
    expect(find.text('тестовое_слово'), findsOneWidget);
    expect(find.text('test_tarjima'), findsOneWidget);

    // Delete that edited word via its ⋮ menu
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('O‘chirish'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ha, o‘chirish'));
    for (var i = 0; i < 15; i++) {
      await tester.pump();
      if (find.text('тестовое_слово').evaluate().isEmpty) break;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    await tester.pumpAndSettle();
    expect(find.text('тестовое_слово'), findsNothing);
    expect(find.text("46 so'z • 0 yodlandi"), findsOneWidget);

    // Verify Flashcard mode toggle on main screen works and shows edit/delete actions
    await tester.tap(find.text('Flashcard'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Tarjimasini ko‘rish'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);

    // Switch to Games tab (index 1)
    await tester.tap(find.byIcon(Icons.extension_outlined));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Tezkor juftlik'), findsOneWidget);

    // Switch to Texts tab (index 2)
    await tester.tap(find.byIcon(Icons.auto_stories_outlined));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Yangi matn yaratish'), findsOneWidget);

    // Switch to AI Chat tab (index 3) and test Audio Chat toggle
    await tester.tap(find.byIcon(Icons.smart_toy_outlined));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Uch tilli AI Tutor'), findsOneWidget);
    await tester.tap(find.text('Audio'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Jonli Audio Chat'), findsOneWidget);
    expect(find.text('Gapirish uchun bosing'), findsOneWidget);

    // API key state checks: false without custom/built-in key, true when saved, false when deleted
    expect(controller.hasApiKey, isFalse);
    await tester.runAsync(() => controller.saveApiKey('AIzaCustomTestKey'));
    expect(controller.hasCustomApiKey, isTrue);
    expect(controller.hasApiKey, isTrue);
    expect(controller.apiKey, 'AIzaCustomTestKey');
    await tester.runAsync(() => controller.deleteApiKey());
    expect(controller.hasCustomApiKey, isFalse);
    expect(controller.hasApiKey, isFalse);

    await tester.runAsync(() => db.close());
  });
}
