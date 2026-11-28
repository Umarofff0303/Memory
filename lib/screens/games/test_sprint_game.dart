import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models/language_pair.dart';
import '../../models/word_entry.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import 'game_summary_view.dart';

/// "Test sprint": 60-second multiple-choice speed quiz over saved vocabulary.
class TestSprintGameScreen extends StatefulWidget {
  const TestSprintGameScreen({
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
  State<TestSprintGameScreen> createState() => _TestSprintGameScreenState();
}

class _SprintQuestion {
  const _SprintQuestion({
    required this.word,
    required this.prompt,
    required this.correctAnswer,
    required this.options,
  });

  final WordEntry word;
  final String prompt;
  final String correctAnswer;
  final List<String> options;
}

class _TestSprintGameScreenState extends State<TestSprintGameScreen> {
  static const int _sprintDurationSeconds = 60;

  final Random _rng = Random();
  late List<WordEntry> _deckCycle;
  int _cycleIndex = 0;
  late _SprintQuestion _question;

  int _secondsLeft = _sprintDurationSeconds;
  int _score = 0;
  int _correctCount = 0;
  int _answeredCount = 0;
  int _streak = 0;
  int? _chosenOptionIndex;
  bool _locked = false;
  bool _finished = false;
  final List<WordEntry> _missed = [];
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _startSprint();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startSprint() {
    _countdownTimer?.cancel();
    _deckCycle = [...widget.words]..shuffle(_rng);
    _cycleIndex = 0;
    _secondsLeft = _sprintDurationSeconds;
    _score = 0;
    _correctCount = 0;
    _answeredCount = 0;
    _streak = 0;
    _chosenOptionIndex = null;
    _locked = false;
    _finished = false;
    _missed.clear();
    _buildNextQuestion();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _finished) return;
      if (_secondsLeft <= 1) {
        _countdownTimer?.cancel();
        setState(() {
          _secondsLeft = 0;
          _finished = true;
        });
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _buildNextQuestion() {
    if (_cycleIndex >= _deckCycle.length) {
      _deckCycle.shuffle(_rng);
      _cycleIndex = 0;
    }
    final target = _deckCycle[_cycleIndex++];
    final aligned = target.alignedForPair(widget.pair, swapped: widget.swapped);

    final distractorPool = widget.words
        .map((w) => w.alignedForPair(widget.pair, swapped: widget.swapped).answer)
        .where((ans) => ans != aligned.answer)
        .toSet()
        .toList()
      ..shuffle(_rng);

    final options = [aligned.answer, ...distractorPool.take(3)]..shuffle(_rng);
    _question = _SprintQuestion(
      word: target,
      prompt: aligned.prompt,
      correctAnswer: aligned.answer,
      options: options,
    );
    _chosenOptionIndex = null;
    _locked = false;
  }

  void _selectOption(int index) {
    if (_locked || _finished) return;
    final chosen = _question.options[index];
    final isCorrect = chosen == _question.correctAnswer;

    setState(() {
      _locked = true;
      _chosenOptionIndex = index;
      _answeredCount++;
      if (isCorrect) {
        _correctCount++;
        _streak++;
        _score += 10 + min(_streak, 5) * 3;
      } else {
        _streak = 0;
        _missed.add(_question.word);
      }
    });

    Future.delayed(const Duration(milliseconds: 480), () {
      if (!mounted || _finished) return;
      setState(_buildNextQuestion);
    });
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = _sprintDurationSeconds - _secondsLeft;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Test sprint'),
        actions: [
          if (!_finished)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: (_secondsLeft <= 10
                            ? Colors.red.shade600
                            : AppTheme.primary)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${_secondsLeft}s',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: _secondsLeft <= 10
                          ? Colors.red.shade700
                          : AppTheme.primary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _finished
          ? GameSummaryView(
              title: 'Test sprint',
              score: _score,
              correctCount: _correctCount,
              totalCount: _answeredCount,
              durationSeconds: elapsed,
              missedWords: _missed,
              pair: widget.pair,
              swapped: widget.swapped,
              controller: widget.controller,
              onPlayAgain: () => setState(_startSprint),
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LinearProgressIndicator(
                    value: _secondsLeft / _sprintDurationSeconds,
                    minHeight: 7,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        'Ball: $_score',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'To‘g‘ri: $_correctCount/$_answeredCount',
                        style: const TextStyle(color: Color(0xFF64748B)),
                      ),
                      const Spacer(),
                      if (_streak >= 2)
                        Text(
                          '🔥 ${_streak}x',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppTheme.hardWordColor,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          if (_question.word.extraNote.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _question.word.extraNote,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ),
                          Text(
                            _question.prompt,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ...List.generate(_question.options.length, (i) {
                    final option = _question.options[i];
                    final isCorrect = option == _question.correctAnswer;
                    final isChosen = _chosenOptionIndex == i;

                    Color bg = Colors.white;
                    Color border = AppTheme.outlineVariant;
                    Color fg = const Color(0xFF0F172A);

                    if (_locked) {
                      if (isCorrect) {
                        bg = const Color(0xFFECFDF5);
                        border = AppTheme.masteredWordColor;
                        fg = const Color(0xFF065F46);
                      } else if (isChosen) {
                        bg = const Color(0xFFFEF2F2);
                        border = Colors.red.shade500;
                        fg = Colors.red.shade800;
                      }
                    }

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: bg,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () => _selectOption(i),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 15,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: border,
                                width: _locked && (isCorrect || isChosen)
                                    ? 1.8
                                    : 1.2,
                              ),
                            ),
                            child: Text(
                              option,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                color: fg,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}
