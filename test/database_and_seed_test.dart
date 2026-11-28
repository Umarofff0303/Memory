import 'package:flutter_test/flutter_test.dart';
import 'package:memory_vocab/data/app_database.dart';
import 'package:memory_vocab/data/seed_data.dart';
import 'package:memory_vocab/models/generated_text.dart';
import 'package:memory_vocab/models/language_pair.dart';
import 'package:memory_vocab/models/word_entry.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('First launch seeds «УЛИЦА – KO‘CHA» - 3 with 47 words', () async {
    final db = AppDatabase(
      customPath: inMemoryDatabasePath,
      databaseFactoryOverride: databaseFactoryFfi,
    );

    final decks = await db.getDecks();
    expect(decks.length, 1);
    expect(decks.first.title, SeedData.initialDeckTitle);

    final words = await db.getAllWords();
    expect(words.length, 47);

    final nouns =
        words.where((w) => w.extraNote == SeedData.nounsCategory).toList();
    final verbs =
        words.where((w) => w.extraNote == SeedData.verbsCategory).toList();
    expect(nouns.length, 22);
    expect(verbs.length, 25);

    expect(
      words.any((w) => w.wordTarget == 'bog‘' && w.wordSource == 'сад'),
      isTrue,
    );
    expect(
      words.any(
        (w) =>
            w.wordTarget == 'yo‘qolib qolmoq' && w.wordSource == 'исчезнуть',
      ),
      isTrue,
    );

    await db.close();
  });

  test('30-day cleanup deletes only >=30-day generated_texts, never words',
      () async {
    final db = AppDatabase(
      customPath: inMemoryDatabasePath,
      databaseFactoryOverride: databaseFactoryFfi,
    );

    final now = DateTime.utc(2026, 11, 27, 12);

    await db.insertGeneratedText(
      GeneratedTextEntry(
        title: 'Day 29 text',
        content: 'Recent content',
        languagePair: LanguagePair.ruUz.id,
        usedWordsJson: '[]',
        createdAt: now.subtract(const Duration(days: 29)),
      ),
    );
    await db.insertGeneratedText(
      GeneratedTextEntry(
        title: 'Day 30 text',
        content: 'Expired at 30 days',
        languagePair: LanguagePair.enUz.id,
        usedWordsJson: '[]',
        createdAt: now.subtract(const Duration(days: 30)),
      ),
    );
    await db.insertGeneratedText(
      GeneratedTextEntry(
        title: 'Day 45 text',
        content: 'Expired at 45 days',
        languagePair: LanguagePair.ruEn.id,
        usedWordsJson: '[]',
        createdAt: now.subtract(const Duration(days: 45)),
      ),
    );

    final deletedCount = await db.cleanupExpiredGeneratedTexts(now: now);
    expect(deletedCount, 2);

    final remainingTexts = await db.getGeneratedTexts();
    expect(remainingTexts.length, 1);
    expect(remainingTexts.first.title, 'Day 29 text');
    expect(remainingTexts.first.daysRemaining(now), 1);

    // Words must NEVER be auto-deleted.
    final words = await db.getAllWords();
    expect(words.length, 47);

    // Verify status update works cleanly.
    final firstWord = words.first;
    await db.updateWordStatus(firstWord.id!, WordStatus.hard);
    final updatedWords = await db.getAllWords();
    final reloaded = updatedWords.firstWhere((w) => w.id == firstWord.id);
    expect(reloaded.status, WordStatus.hard);

    await db.close();
  });
}
