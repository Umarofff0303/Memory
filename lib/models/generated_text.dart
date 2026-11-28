import 'dart:convert';

import 'language_pair.dart';

/// Text formats supported in the "Matn" generator tab.
enum GeneratedTextType {
  shortStory('Qisqa hikoya', 'A short, natural story'),
  dialogue('Dialog', 'A realistic two-person conversation'),
  practicalText('Amaliy matn', 'A practical everyday text or announcement');

  const GeneratedTextType(this.label, this.promptDescription);

  final String label;
  final String promptDescription;
}

/// Word reference stored inside `used_words_json`.
class UsedWordRef {
  const UsedWordRef({
    required this.word,
    required this.translation,
    this.matchedForms = const [],
  });

  final String word;
  final String translation;
  final List<String> matchedForms;

  Map<String, Object?> toJson() => {
        'word': word,
        'translation': translation,
        'matched_forms': matchedForms,
      };

  factory UsedWordRef.fromDynamic(Object? raw) {
    if (raw is String) {
      return UsedWordRef(word: raw, translation: '', matchedForms: [raw]);
    }
    if (raw is Map) {
      final word = (raw['word'] ?? '').toString().trim();
      final translation = (raw['translation'] ?? '').toString().trim();
      final formsRaw = raw['matched_forms'];
      final forms = <String>[];
      if (formsRaw is List) {
        for (final item in formsRaw) {
          final text = item.toString().trim();
          if (text.isNotEmpty) forms.add(text);
        }
      }
      if (word.isNotEmpty && !forms.contains(word)) {
        forms.add(word);
      }
      return UsedWordRef(
        word: word,
        translation: translation,
        matchedForms: forms,
      );
    }
    return const UsedWordRef(word: '', translation: '');
  }
}

/// AI-generated study text persisted in `generated_texts` (30-day auto-expiry).
class GeneratedTextEntry {
  const GeneratedTextEntry({
    this.id,
    required this.title,
    required this.content,
    required this.languagePair,
    required this.usedWordsJson,
    required this.createdAt,
  });

  static const int retentionDays = 30;

  final int? id;
  final String title;
  final String content;
  final String languagePair;
  final String usedWordsJson;
  final DateTime createdAt;

  LanguagePair get pair => LanguagePair.fromId(languagePair);

  /// Days remaining before automatic 30-day deletion.
  int daysRemaining([DateTime? now]) {
    final current = (now ?? DateTime.now()).toUtc();
    final elapsed = current.difference(createdAt.toUtc()).inDays;
    final remaining = retentionDays - elapsed;
    return remaining < 0 ? 0 : remaining;
  }

  bool isExpired([DateTime? now]) {
    final current = (now ?? DateTime.now()).toUtc();
    return current.difference(createdAt.toUtc()).inDays >= retentionDays;
  }

  String expiryBadgeText([DateTime? now]) {
    final remaining = daysRemaining(now);
    if (remaining <= 0) return 'Bugun o‘chadi';
    return '$remaining kundan keyin o‘chadi';
  }

  List<UsedWordRef> get usedWords {
    try {
      final decoded = jsonDecode(usedWordsJson);
      if (decoded is List) {
        return decoded
            .map(UsedWordRef.fromDynamic)
            .where((item) => item.word.isNotEmpty || item.matchedForms.isNotEmpty)
            .toList();
      }
    } catch (_) {
      // Fallback gracefully when JSON is malformed.
    }
    return const [];
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'content': content,
      'language_pair': languagePair,
      'used_words_json': usedWordsJson,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory GeneratedTextEntry.fromMap(Map<String, Object?> map) {
    return GeneratedTextEntry(
      id: map['id'] as int?,
      title: (map['title'] as String? ?? '').trim(),
      content: (map['content'] as String? ?? '').trim(),
      languagePair: (map['language_pair'] as String? ?? 'ru_uz').trim(),
      usedWordsJson: (map['used_words_json'] as String? ?? '[]').trim(),
      createdAt: DateTime.parse(map['created_at'] as String).toUtc(),
    );
  }
}
