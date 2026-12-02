import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models/language_pair.dart';
import '../../models/word_entry.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import '../../utils/answer_matcher.dart';
import 'game_summary_view.dart';
import 'game_ui.dart';

/// "Yoddan yozish": recall and type the missing translation with letter hints.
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
    if (_questions.isEmpty) return;
    final aligned = _questions[_index].alignedForPair(
      widget.pair,
      swapped: widget.swapped,
    );
    final answer = aligned.answer;
    var next = _hintLetters;
    while (next < answer.length) {
      final ch = answer[next];
      next++;
      if (ch != ' ' && ch != ',' && ch != ';') {
        break;
      }
    }
    if (next != _hintLetters) {
      setState(() => _hintLetters = next);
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
    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Yoddan yozish')),
        body: const Center(child: Text('Mashq uchun so‘z topilmadi.')),
      );
    }
    final current = _questions[_index];
    final aligned = current.alignedForPair(
      widget.pair,
      swapped: widget.swapped,
    );
    final answerLabel = LanguagePair.languageNameForCode(aligned.answerCode);

    return Scaffold(
      appBar: AppBar(title: const Text('Yoddan yozish')),
      body: _finished
          ? GameSummaryView(
              title: 'Yoddan yozish',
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
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                GameProgressHeader(
                  label: 'Savol ${_index + 1} / ${_questions.length}',
                  progress: (_index + 1) / _questions.length,
                  value: '${_questions.length - _index - 1} ta qoldi',
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    GameStatPill(
                      icon: Icons.stars_rounded,
                      label: 'Ball',
                      value: '$_score',
                      color: AppTheme.tertiary,
                    ),
                    const SizedBox(width: 8),
                    GameStatPill(
                      icon: Icons.timer_outlined,
                      label: 'Vaqt',
                      value: '${_elapsedSeconds}s',
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 8),
                    GameStatPill(
                      icon: Icons.lightbulb_outline_rounded,
                      label: 'Yordam',
                      value: '$_hintLetters harf',
                      color: AppTheme.hardWordColor,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                GamePromptCard(
                  prompt: aligned.prompt,
                  note: current.extraNote.isEmpty ? null : current.extraNote,
                  eyebrow: 'TARJIMASINI ESLANG',
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(color: AppTheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppTheme.primarySoft,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          Icons.edit_note_rounded,
                          size: 19,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$answerLabel tarjimasi',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppTheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _checked
                                  ? aligned.answer
                                  : _maskedPreview(aligned.answer),
                              style: const TextStyle(
                                fontSize: 16,
                                letterSpacing: 1,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'JAVOBINGIZ',
                  style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _answerCtrl,
                  focusNode: _focusNode,
                  autofocus: true,
                  enabled: !_checked,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _checkAnswer(),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.keyboard_alt_outlined),
                    labelText: '$answerLabel so‘zni yozing',
                    hintText: 'Tarjimani kiriting',
                  ),
                ),
                const SizedBox(height: 14),
                if (_checked)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: _lastCorrect
                          ? AppTheme.secondarySoft
                          : const Color(0xFFFEF0EE),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _lastCorrect
                            ? AppTheme.masteredWordColor
                            : Colors.red.shade400,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              _lastCorrect
                                  ? Icons.check_circle_rounded
                                  : Icons.lightbulb_rounded,
                              color: _lastCorrect
                                  ? AppTheme.secondary
                                  : AppTheme.tertiary,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _lastCorrect
                                  ? 'Ajoyib, to‘g‘ri!'
                                  : 'Keyingi safar eslab qolasiz',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _lastCorrect
                                    ? AppTheme.secondary
                                    : AppTheme.tertiary,
                              ),
                            ),
                          ],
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
                          icon: const Icon(
                            Icons.lightbulb_outline_rounded,
                            size: 18,
                          ),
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
