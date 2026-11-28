/// Normalizes Uzbek/Russian/English vocabulary answers for quiz checking.
class AnswerMatcher {
  AnswerMatcher._();

  static final RegExp _apostrophePattern = RegExp(
    "[\u02BB\u02BC\u2018\u2019\u0060\u00B4'’‘]",
  );
  static final RegExp _parentheticalPattern = RegExp(r'\([^)]*\)|\[[^\]]*\]');
  static final RegExp _multiSpacePattern = RegExp(r'\s+');

  static String normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll(_apostrophePattern, "'")
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll(_multiSpacePattern, ' ')
        .trim();
  }

  /// Extracts acceptable answer variants (full answer, comma/semicolon synonyms,
  /// and parenthetical-stripped cores).
  static Set<String> acceptableVariants(String expected) {
    final variants = <String>{};

    void addCandidate(String raw) {
      final norm = normalize(raw);
      if (norm.isNotEmpty) {
        variants.add(norm);
      }
      final stripped = normalize(raw.replaceAll(_parentheticalPattern, ' '));
      if (stripped.isNotEmpty) {
        variants.add(stripped);
      }
    }

    addCandidate(expected);

    for (final part in expected.split(RegExp(r'[,;/]'))) {
      addCandidate(part);
    }

    // Handle dash-prefixed abbreviations like "ООО – общество ..."
    if (expected.contains('–') || expected.contains('—')) {
      for (final part in expected.split(RegExp(r'[–—]'))) {
        addCandidate(part);
      }
    }

    return variants;
  }

  static bool isMatch({
    required String userInput,
    required String expectedAnswer,
  }) {
    final cleanUser = normalize(userInput);
    if (cleanUser.isEmpty) return false;
    final variants = acceptableVariants(expectedAnswer);
    return variants.contains(cleanUser);
  }
}
