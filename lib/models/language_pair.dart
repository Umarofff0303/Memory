/// Supported bidirectional vocabulary language pairs.
enum LanguagePair {
  ruUz(
    id: 'ru_uz',
    sourceCode: 'ru',
    targetCode: 'uz',
    displayLabel: 'Rus ↔ O‘zbek',
    sourceDisplayName: 'Ruscha',
    targetDisplayName: 'O‘zbekcha',
    sourceShort: 'RU',
    targetShort: 'UZ',
  ),
  enUz(
    id: 'en_uz',
    sourceCode: 'en',
    targetCode: 'uz',
    displayLabel: 'Ingliz ↔ O‘zbek',
    sourceDisplayName: 'Inglizcha',
    targetDisplayName: 'O‘zbekcha',
    sourceShort: 'EN',
    targetShort: 'UZ',
  ),
  ruEn(
    id: 'ru_en',
    sourceCode: 'ru',
    targetCode: 'en',
    displayLabel: 'Rus ↔ Ingliz',
    sourceDisplayName: 'Ruscha',
    targetDisplayName: 'Inglizcha',
    sourceShort: 'RU',
    targetShort: 'EN',
  );

  const LanguagePair({
    required this.id,
    required this.sourceCode,
    required this.targetCode,
    required this.displayLabel,
    required this.sourceDisplayName,
    required this.targetDisplayName,
    required this.sourceShort,
    required this.targetShort,
  });

  final String id;
  final String sourceCode;
  final String targetCode;
  final String displayLabel;
  final String sourceDisplayName;
  final String targetDisplayName;
  final String sourceShort;
  final String targetShort;

  /// Checks whether two language codes belong to this pair regardless of direction.
  bool matches(String a, String b) {
    final normA = a.trim().toLowerCase();
    final normB = b.trim().toLowerCase();
    return (normA == sourceCode && normB == targetCode) ||
        (normA == targetCode && normB == sourceCode);
  }

  /// Human-readable language name for an ISO-639-1 code.
  static String languageNameForCode(String code) {
    switch (code.trim().toLowerCase()) {
      case 'ru':
        return 'Ruscha';
      case 'uz':
        return 'O‘zbekcha';
      case 'en':
        return 'Inglizcha';
      default:
        return code.toUpperCase();
    }
  }

  /// English prompt name for Gemini system instructions.
  static String promptLanguageName(String code) {
    switch (code.trim().toLowerCase()) {
      case 'ru':
        return 'Russian';
      case 'uz':
        return 'Uzbek (Latin script)';
      case 'en':
        return 'English';
      default:
        return code;
    }
  }

  static LanguagePair fromId(String id) {
    for (final pair in LanguagePair.values) {
      if (pair.id == id) return pair;
    }
    return LanguagePair.ruUz;
  }
}
