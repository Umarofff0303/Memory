import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/deck.dart';
import '../models/generated_text.dart';
import '../models/word_entry.dart';
import 'seed_data.dart';

/// Local SQLite database storing decks, vocabulary words, and 30-day generated texts.
class AppDatabase {
  AppDatabase({
    this.customPath,
    this.databaseFactoryOverride,
  });

  static const String dbFileName = 'memory_vocab.db';
  static const int dbVersion = 1;

  final String? customPath;
  final DatabaseFactory? databaseFactoryOverride;

  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;

    final factory = databaseFactoryOverride ?? databaseFactory;
    final path = customPath ?? p.join(await getDatabasesPath(), dbFileName);

    _db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: dbVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
      ),
    );
    return _db!;
  }

  Future<void> close() async {
    final existing = _db;
    if (existing != null && existing.isOpen) {
      await existing.close();
      _db = null;
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE decks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        deck_id INTEGER NOT NULL,
        source_lang TEXT NOT NULL,
        target_lang TEXT NOT NULL,
        word_source TEXT NOT NULL,
        word_target TEXT NOT NULL,
        extra_note TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'new',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (deck_id) REFERENCES decks (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE generated_texts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        language_pair TEXT NOT NULL,
        used_words_json TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_words_deck_id ON words (deck_id)',
    );
    await db.execute(
      'CREATE INDEX idx_words_langs ON words (source_lang, target_lang)',
    );
    await db.execute(
      'CREATE INDEX idx_generated_texts_created_at ON generated_texts (created_at)',
    );

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final deckId = await db.insert('decks', {
      'title': SeedData.initialDeckTitle,
      'created_at': nowIso,
    });

    final batch = db.batch();
    for (final item in SeedData.initialWords) {
      batch.insert('words', {
        'deck_id': deckId,
        'source_lang': 'ru',
        'target_lang': 'uz',
        'word_source': item.wordRussian,
        'word_target': item.wordUzbek,
        'extra_note': item.categoryNote,
        'status': WordStatus.newWord.dbValue,
        'created_at': nowIso,
        'updated_at': nowIso,
      });
    }
    await batch.commit(noResult: true);
  }

  // --- Decks CRUD ---

  Future<List<Deck>> getDecks() async {
    final db = await database;
    final rows = await db.query('decks', orderBy: 'id ASC');
    return rows.map(Deck.fromMap).toList();
  }

  Future<Deck> createDeck(String title) async {
    final db = await database;
    final now = DateTime.now().toUtc();
    final cleanTitle = title.trim();
    final id = await db.insert('decks', {
      'title': cleanTitle,
      'created_at': now.toIso8601String(),
    });
    return Deck(id: id, title: cleanTitle, createdAt: now);
  }

  Future<void> renameDeck(int deckId, String newTitle) async {
    final db = await database;
    await db.update(
      'decks',
      {'title': newTitle.trim()},
      where: 'id = ?',
      whereArgs: [deckId],
    );
  }

  Future<void> deleteDeck(int deckId) async {
    final db = await database;
    await db.delete('decks', where: 'id = ?', whereArgs: [deckId]);
  }

  // --- Words CRUD ---

  Future<List<WordEntry>> getAllWords() async {
    final db = await database;
    final rows = await db.query('words', orderBy: 'id DESC');
    return rows.map(WordEntry.fromMap).toList();
  }

  Future<WordEntry> insertWord(WordEntry entry) async {
    final db = await database;
    final now = DateTime.now().toUtc();
    final prepared = entry.copyWith(
      createdAt: entry.createdAt.toUtc(),
      updatedAt: now,
    );
    final id = await db.insert('words', prepared.toMap());
    return prepared.copyWith(id: id);
  }

  Future<List<WordEntry>> insertWordsBatch(List<WordEntry> entries) async {
    if (entries.isEmpty) return const [];
    final db = await database;
    final inserted = <WordEntry>[];
    await db.transaction((txn) async {
      for (final entry in entries) {
        final id = await txn.insert('words', entry.toMap());
        inserted.add(entry.copyWith(id: id));
      }
    });
    return inserted;
  }

  Future<WordEntry> updateWord(WordEntry entry) async {
    final db = await database;
    final now = DateTime.now().toUtc();
    final updated = entry.copyWith(updatedAt: now);
    await db.update(
      'words',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [updated.id],
    );
    return updated;
  }

  Future<void> updateWordStatus(int wordId, WordStatus status) async {
    final db = await database;
    await db.update(
      'words',
      {
        'status': status.dbValue,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [wordId],
    );
  }

  Future<void> deleteWord(int wordId) async {
    final db = await database;
    await db.delete('words', where: 'id = ?', whereArgs: [wordId]);
  }

  // --- Generated Texts CRUD + 30-day Auto-Expiration ---

  /// Deletes ONLY generated texts whose age is >= 30 days.
  /// Vocabulary words and decks are never auto-deleted.
  Future<int> cleanupExpiredGeneratedTexts({DateTime? now}) async {
    final db = await database;
    final current = (now ?? DateTime.now()).toUtc();
    final rows = await db.query(
      'generated_texts',
      columns: ['id', 'created_at'],
    );
    final expiredIds = <int>[];
    for (final row in rows) {
      final id = row['id'] as int?;
      final createdRaw = row['created_at'] as String?;
      if (id == null || createdRaw == null) continue;
      final createdAt = DateTime.tryParse(createdRaw)?.toUtc();
      if (createdAt == null) continue;
      if (current.difference(createdAt).inDays >=
          GeneratedTextEntry.retentionDays) {
        expiredIds.add(id);
      }
    }
    if (expiredIds.isEmpty) return 0;
    await db.transaction((txn) async {
      for (final id in expiredIds) {
        await txn.delete('generated_texts', where: 'id = ?', whereArgs: [id]);
      }
    });
    return expiredIds.length;
  }

  Future<List<GeneratedTextEntry>> getGeneratedTexts() async {
    final db = await database;
    final rows = await db.query(
      'generated_texts',
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(GeneratedTextEntry.fromMap).toList();
  }

  Future<GeneratedTextEntry> insertGeneratedText(
    GeneratedTextEntry entry,
  ) async {
    final db = await database;
    final id = await db.insert('generated_texts', entry.toMap());
    return GeneratedTextEntry(
      id: id,
      title: entry.title,
      content: entry.content,
      languagePair: entry.languagePair,
      usedWordsJson: entry.usedWordsJson,
      createdAt: entry.createdAt.toUtc(),
    );
  }

  Future<void> deleteGeneratedText(int id) async {
    final db = await database;
    await db.delete('generated_texts', where: 'id = ?', whereArgs: [id]);
  }
}
