import 'language_pair.dart';

/// Memorization status stored in the `words.status` column.
enum WordStatus {
  newWord('new', 'Yangi'),
  hard('hard', 'Qiyin'),
  mastered('mastered', 'Yodlangan');

  const WordStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static WordStatus fromDb(String? value) {
    for (final status in WordStatus.values) {
      if (status.dbValue == value) return status;
    }
    return WordStatus.newWord;
  }
}

/// Vocabulary entry persisted in the `words` SQLite table.
class WordEntry {
  const WordEntry({
    this.id,
    required this.deckId,
    required this.sourceLang,
    required this.targetLang,
    required this.wordSource,
    required this.wordTarget,
    this.extraNote = '',
    this.status = WordStatus.newWord,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final int deckId;
  final String sourceLang;
  final String targetLang;
  final String wordSource;
  final String wordTarget;
  final String extraNote;
  final WordStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Returns the term aligned to [pair.sourceCode] and [pair.targetCode],
  /// flipping if [swapped] is true.
  ({String prompt, String answer, String promptCode, String answerCode})
      alignedForPair(LanguagePair pair, {bool swapped = false}) {
    final bool sameOrder = sourceLang == pair.sourceCode;
    final String left = sameOrder ? wordSource : wordTarget;
    final String right = sameOrder ? wordTarget : wordSource;
    if (swapped) {
      return (
        prompt: right,
        answer: left,
        promptCode: pair.targetCode,
        answerCode: pair.sourceCode,
      );
    }
    return (
      prompt: left,
      answer: right,
      promptCode: pair.sourceCode,
      answerCode: pair.targetCode,
    );
  }

  /// Returns the phrase stored for [langCode] when present.
  String textForLanguage(String langCode) {
    if (sourceLang == langCode) return wordSource;
    if (targetLang == langCode) return wordTarget;
    return wordSource;
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'deck_id': deckId,
      'source_lang': sourceLang,
      'target_lang': targetLang,
      'word_source': wordSource,
      'word_target': wordTarget,
      'extra_note': extraNote,
      'status': status.dbValue,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory WordEntry.fromMap(Map<String, Object?> map) {
    return WordEntry(
      id: map['id'] as int?,
      deckId: map['deck_id'] as int,
      sourceLang: (map['source_lang'] as String? ?? '').trim(),
      targetLang: (map['target_lang'] as String? ?? '').trim(),
      wordSource: (map['word_source'] as String? ?? '').trim(),
      wordTarget: (map['word_target'] as String? ?? '').trim(),
      extraNote: (map['extra_note'] as String? ?? '').trim(),
      status: WordStatus.fromDb(map['status'] as String?),
      createdAt: DateTime.parse(map['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(map['updated_at'] as String).toUtc(),
    );
  }

  WordEntry copyWith({
    int? id,
    int? deckId,
    String? sourceLang,
    String? targetLang,
    String? wordSource,
    String? wordTarget,
    String? extraNote,
    WordStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return WordEntry(
      id: id ?? this.id,
      deckId: deckId ?? this.deckId,
      sourceLang: sourceLang ?? this.sourceLang,
      targetLang: targetLang ?? this.targetLang,
      wordSource: wordSource ?? this.wordSource,
      wordTarget: wordTarget ?? this.wordTarget,
      extraNote: extraNote ?? this.extraNote,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
