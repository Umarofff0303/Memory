import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../models/generated_text.dart';

/// Renders [text] with inline highlight spans for every vocabulary item in [usedWords].
class HighlightedTextView extends StatefulWidget {
  const HighlightedTextView({
    super.key,
    required this.text,
    required this.usedWords,
    this.onWordTapped,
  });

  final String text;
  final List<UsedWordRef> usedWords;
  final ValueChanged<UsedWordRef>? onWordTapped;

  @override
  State<HighlightedTextView> createState() => _HighlightedTextViewState();
}

class _HighlightedTextViewState extends State<HighlightedTextView> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();

    final formToRef = <String, UsedWordRef>{};
    for (final ref in widget.usedWords) {
      for (final form in [...ref.matchedForms, ref.word]) {
        final clean = form.trim();
        if (clean.length >= 2) {
          formToRef.putIfAbsent(clean.toLowerCase(), () => ref);
        }
      }
    }

    if (formToRef.isEmpty || widget.text.isEmpty) {
      return SelectableText(
        widget.text,
        style: const TextStyle(fontSize: 16, height: 1.6),
      );
    }

    final sortedForms = formToRef.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final patternBody = sortedForms.map(RegExp.escape).join('|');
    final regex = RegExp(
      '(?<![\\p{L}\\p{N}])($patternBody)(?![\\p{L}\\p{N}])',
      caseSensitive: false,
      unicode: true,
    );

    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in regex.allMatches(widget.text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: widget.text.substring(cursor, match.start)));
      }
      final matchedSlice = widget.text.substring(match.start, match.end);
      final ref = formToRef[matchedSlice.toLowerCase()];

      TapGestureRecognizer? recognizer;
      if (ref != null && widget.onWordTapped != null) {
        recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onWordTapped!(ref);
        _recognizers.add(recognizer);
      }

      spans.add(
        TextSpan(
          text: matchedSlice,
          recognizer: recognizer,
          style: TextStyle(
            backgroundColor: const Color(0xFFFEF08A),
            color: const Color(0xFF854D0E),
            fontWeight: FontWeight.w700,
            decoration: ref != null ? TextDecoration.underline : null,
            decorationStyle: TextDecorationStyle.dotted,
          ),
        ),
      );
      cursor = match.end;
    }

    if (cursor < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(cursor)));
    }

    return Text.rich(
      TextSpan(
        style: const TextStyle(
          fontSize: 16,
          height: 1.62,
          color: Color(0xFF0F172A),
        ),
        children: spans,
      ),
    );
  }
}
