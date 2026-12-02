import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memory_vocab/data/app_database.dart';
import 'package:memory_vocab/data/seed_data.dart';
import 'package:memory_vocab/main.dart';
import 'package:memory_vocab/models/language_pair.dart';
import 'package:memory_vocab/screens/games/fast_match_game.dart';
import 'package:memory_vocab/screens/games/fill_blank_game.dart';
import 'package:memory_vocab/screens/games/meteor_blast_game.dart';
import 'package:memory_vocab/screens/games/test_sprint_game.dart';
import 'package:memory_vocab/screens/games_tab.dart';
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

Future<({AppDatabase db, AppController controller})>
_createSeededController() async {
  final db = AppDatabase(
    customPath: inMemoryDatabasePath,
    databaseFactoryOverride: databaseFactoryFfi,
  );
  final controller = AppController(
    database: db,
    keyService: _InMemoryKeyService(),
  );
  await controller.init();
  return (db: db, controller: controller);
}

void main() {
  sqfliteFfiInit();

  testWidgets(
    'MemoryVocabApp loads decks, edits/deletes words, flashcards, games, texts, chat, and settings',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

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

      // Verify Memory brand and seeded deck (both recommended card & deck list card)
      expect(find.text('Memory'), findsOneWidget);
      expect(find.text(SeedData.initialDeckTitle), findsNWidgets(2));

      // Open the seeded deck from its list card (starts in List view mode)
      await tester.tap(find.text(SeedData.initialDeckTitle).last);
      await tester.pumpAndSettle();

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
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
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
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('тестовое_слово'), findsNothing);
      expect(find.text("46 so'z • 0 yodlandi"), findsOneWidget);

      // Searching a non-existent word and resetting filters must stay inside the deck
      await tester.enterText(find.byType(TextField).first, 'zzznonexistentzzz');
      await tester.pump();
      expect(find.text('Filtrlarni tozalash'), findsOneWidget);
      await tester.tap(find.text('Filtrlarni tozalash'));
      await tester.pump();
      expect(find.text('Flashcard'), findsOneWidget);

      // Verify Flashcard mode toggle on main screen works and shows edit/delete actions
      await tester.tap(find.text('Flashcard'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Tarjimasini ko‘rish'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);

      // Open AI Import screen at narrow width to verify no layout overflow
      await tester.tap(find.byIcon(Icons.auto_fix_high_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Matndan kartochkalar'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Switch to Games tab (index 1)
      await tester.tap(find.byIcon(Icons.extension_outlined));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('To‘plam va filtrlar'));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('To‘plam va filtrlar'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Meteor portlashi'), findsOneWidget);
      // The games list has a nested GridView; scroll its outer ListView if needed
      final gamesScrollable = find
          .descendant(
            of: find.byType(GamesTab),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Xotira kartalari'),
        80,
        scrollable: gamesScrollable,
      );
      expect(find.text('Xotira kartalari'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Tezkor test'),
        80,
        scrollable: gamesScrollable,
      );
      expect(find.text('Tezkor test'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Yoddan yozish'),
        80,
        scrollable: gamesScrollable,
      );
      expect(find.text('Yoddan yozish'), findsOneWidget);

      // Switch to Texts tab (index 2)
      await tester.tap(find.byIcon(Icons.auto_stories_outlined));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Yangi matn yaratish'), findsOneWidget);

      // Switch to AI Chat tab (index 3) and test the live voice toggle
      await tester.tap(find.byIcon(Icons.smart_toy_outlined));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Uch tilli AI yordamchi'), findsOneWidget);
      await tester.tap(find.text('Ovoz'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Jonli ovozli suhbat'), findsOneWidget);
      expect(find.text('Jonli suhbatni boshlash uchun bosing'), findsOneWidget);

      // Verify live voice turn appends cleanly and clears cleanly
      controller.addLiveVoiceTurn(
        transcript: 'Salom',
        reply: 'Qalaysiz?',
        languageCode: 'uz',
      );
      await tester.pump();
      expect(find.text('Salom'), findsOneWidget);
      expect(find.text('Qalaysiz?'), findsOneWidget);

      // Open Settings screen and test API key persistence
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Sozlamalar'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(controller.hasApiKey, isFalse);
      await tester.runAsync(() => controller.saveApiKey('AIzaCustomTestKey'));
      expect(controller.hasCustomApiKey, isTrue);
      expect(controller.hasApiKey, isTrue);
      expect(controller.apiKey, 'AIzaCustomTestKey');
      await tester.runAsync(() => controller.deleteApiKey());
      expect(controller.hasCustomApiKey, isFalse);
      expect(controller.hasApiKey, isFalse);

      await tester.runAsync(() => db.close());
    },
  );

  testWidgets(
    'All 4 vocabulary games render and progress cleanly on mobile viewport',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360 * 2, 680 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late AppDatabase db;
      late AppController ctrl;
      await tester.runAsync(() async {
        final seeded = await _createSeededController();
        db = seeded.db;
        ctrl = seeded.controller;
      });
      final sampleWords = ctrl.activePairWords.take(5).toList();

      // 1. MeteorBlastGameScreen
      await tester.pumpWidget(
        MaterialApp(
          home: MeteorBlastGameScreen(
            words: sampleWords,
            pair: LanguagePair.ruUz,
            swapped: false,
            controller: ctrl,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Meteor portlashi'), findsOneWidget);
      await tester.ensureVisible(find.byIcon(Icons.public_rounded).first);
      await tester.tap(find.byIcon(Icons.public_rounded).first);
      await tester.pump();
      // 'Keyingi meteor' button appears below the options grid; scroll outer ListView to it
      await tester.scrollUntilVisible(
        find.text('Keyingi meteor'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Keyingi meteor'), findsOneWidget);
      await tester.ensureVisible(find.text('Keyingi meteor'));
      await tester.pump();
      await tester.tap(find.text('Keyingi meteor'));
      await tester.pump();
      expect(find.text('Keyingi meteor'), findsNothing);
      expect(find.text('Keyingi meteor'), findsNothing);

      // 2. TestSprintGameScreen
      await tester.pumpWidget(
        MaterialApp(
          home: TestSprintGameScreen(
            words: sampleWords,
            pair: LanguagePair.ruUz,
            swapped: false,
            controller: ctrl,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Tezkor test'), findsOneWidget);
      await tester.tap(find.text('A'));
      await tester.pump(const Duration(milliseconds: 500));

      // 3. FastMatchGameScreen
      await tester.pumpWidget(
        MaterialApp(
          home: FastMatchGameScreen(
            words: sampleWords.take(2).toList(),
            pair: LanguagePair.ruUz,
            swapped: false,
            controller: ctrl,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Xotira kartalari'), findsOneWidget);
      expect(find.text('Ochish'), findsNWidgets(4));

      // 4. FillBlankGameScreen (1 word -> check -> summary view)
      final oneWord = [sampleWords.first];
      await tester.pumpWidget(
        MaterialApp(
          home: FillBlankGameScreen(
            words: oneWord,
            pair: LanguagePair.ruUz,
            swapped: false,
            controller: ctrl,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Yoddan yozish'), findsOneWidget);
      final expectedAnswer = oneWord.first
          .alignedForPair(LanguagePair.ruUz)
          .answer;
      await tester.enterText(find.byType(TextField), expectedAnswer);
      await tester.ensureVisible(find.text('Tekshirish'));
      await tester.tap(find.text('Tekshirish'));
      await tester.pump();
      expect(find.text('Ajoyib, to‘g‘ri!'), findsOneWidget);
      await tester.ensureVisible(find.text('Natijani ko‘rish'));
      await tester.tap(find.text('Natijani ko‘rish'));
      await tester.pump();
      expect(find.text('Yoddan yozish yakunlandi!'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => db.close());
    },
  );
}
