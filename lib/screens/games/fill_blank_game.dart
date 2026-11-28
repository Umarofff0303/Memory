import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models/language_pair.dart';
import '../../models/word_entry.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import '../../utils/answer_matcher.dart';
import 'game_summary_view.dart';

/// "Bo‘sh joyni to‘ldir": recall and type the missing translation with letter hints.
class FillBlankGameScreen extends StatefulWidget {
  const FillBlankGameScreen({
    super.key,
    required this.words,
    required this.pair,
    required this.swapped,
    required this.controller,
  });

  final List<WordEntry> words;
  final LanguagePair pair;
  final bool swapped;
  final AppController controller;

  @override
  State<FillBlankGameScreen> createState() => _FillBlankGameScreenState();
}

class _FillBlankGameScreenState extends State<FillBlankGameScreen> {
  final TextEditingController _answerCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final Random _rng = Random();

  late List<WordEntry> _questions;
  int _index = 0;
  int _hintLetters = 0;
  int _score = 0;
  int _correctCount = 0;
  int _elapsedSeconds = 0;
  bool _checked = false;
  bool _lastCorrect = false;
  bool _finished = false;
  final List<WordEntry> _missed = [];
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _startNewGame();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _answerCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startNewGame() {
    _clockTimer?.cancel();
    final shuffled = [...widget.words]..shuffle(_rng);
    _questions = shuffled.take(min(10, shuffled.length)).toList();
    _index = 0;
    _hintLetters = 0;
    _score = 0;
    _correctCount = 0;
    _elapsedSeconds = 0;
    _checked = false;
    _lastCorrect = false;
    _finished = false;
    _missed.clear();
    _answerCtrl.clear();

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_finished) {
        setState(() => _elapsedSeconds++);
      }
    });
  }

  void _revealHint() {
    final aligned = _questions[_index].alignedForPair(
      widget.pair,
      swapped: widget.swapped,
    );
    if (_hintLetters < aligned.answer.length) {
      setState(() => _hintLetters++);
    }
  }

  void _checkAnswer() {
    if (_checked) {
      _nextQuestion();
      return;
    }

    final word = _questions[_index];
    final aligned = word.alignedForPair(widget.pair, swapped: widget.swapped);
    final correct = AnswerMatcher.isMatch(
      userInput: _answerCtrl.text,
      expectedAnswer: aligned.answer,
    );

    setState(() {
      _checked = true;
      _lastCorrect = correct;
      if (correct) {
        _correctCount++;
        _score += max(5, 15 - _hintLetters * 2);
      } else {
        _missed.add(word);
      }
    });
  }

  void _nextQuestion() {
    if (_index + 1 >= _questions.length) {
      _clockTimer?.cancel();
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _index++;
      _hintLetters = 0;
      _checked = false;
      _lastCorrect = false;
      _answerCtrl.clear();
    });
    _focusNode.requestFocus();
  }

  String _maskedPreview(String answer) {
    final chars = answer.split('');
    final buffer = StringBuffer();
    for (var i = 0; i < chars.length; i++) {
      final ch = chars[i];
      if (i < _hintLetters || ch == ' ' || ch == ',' || ch == ';') {
        buffer.write(ch);
      } else {
        buffer.write('_');
      }
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final current = _questions[_index];
    final aligned = current.alignedForPair(widget.pair, swapped: widget.swapped);
    final answerLabel = LanguagePair.languageNameForCode(aligned.answerCode);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bo‘sh joyni to‘ldir'),
        actions: [
          if (!_finished)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  '${_index + 1}/${_questions.length} • $_score ball',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _finished
          ? GameSummaryView(
              title: 'Bo‘sh joyni to‘ldir',
              score: _score,
              correctCount: _correctCount,
              totalCount: _questions.length,
              durationSeconds: _elapsedSeconds,
              missedWords: _missed,
              pair: widget.pair,
              swapped: widget.swapped,
              controller: widget.controller,
              onPlayAgain: () => setState(_startNewGame),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                LinearProgressIndicator(
                  value: (_index + 1) / _questions.length,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(6),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (current.extraNote.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              current.extraNote,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF475569),
                              ),
                            ),
                          ),
                        Text(
                          aligned.prompt,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.outlineVariant),
                          ),
                          child: Text(
                            '$answerLabel tarjimasi: ${_checked ? aligned.answer : _maskedPreview(aligned.answer)}',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _answerCtrl,
                  focusNode: _focusNode,
                  autofocus: true,
                  enabled: !_checked,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _checkAnswer(),
                  decoration: InputDecoration(
                    labelText: '$answerLabel so‘zni yozing',
                    hintText: 'Javobingizni kiriting...',
                  ),
                ),
                const SizedBox(height: 12),
                if (_checked)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _lastCorrect
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _lastCorrect
                            ? AppTheme.masteredWordColor
                            : Colors.red.shade400,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _lastCorrect ? 'To‘g‘ri!' : 'Noto‘g‘ri',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: _lastCorrect
                                ? const Color(0xFF065F46)
                                : Colors.red.shade800,
                          ),
                        ),
                        if (!_lastCorrect) ...[
                          const SizedBox(height: 4),
                          Text(
                            'To‘g‘ri javob: ${aligned.answer}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ],
                    ),
                  ),
                Row(
                  children: [
                    if (!_checked) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _revealHint,
                          icon: const Icon(Icons.lightbulb_outline_rounded,
                              size: 18),
                          label: const Text('Yordam (harf)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: _checkAnswer,
                        child: Text(
                          _checked
                              ? (_index + 1 >= _questions.length
                                  ? 'Natijani ko‘rish'
                                  : 'Keyingi savol')
                              : 'Tekshirish',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
