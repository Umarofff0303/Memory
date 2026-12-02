import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models/language_pair.dart';
import '../../models/word_entry.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import 'game_summary_view.dart';
import 'game_ui.dart';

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
  Timer? _nextQuestionTimer;

  @override
  void initState() {
    super.initState();
    _startSprint();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _nextQuestionTimer?.cancel();
    super.dispose();
  }

  void _startSprint() {
    _countdownTimer?.cancel();
    _nextQuestionTimer?.cancel();
    _deckCycle =
        widget.words
            .where(
              (w) => w
                  .alignedForPair(widget.pair, swapped: widget.swapped)
                  .answer
                  .trim()
                  .isNotEmpty,
            )
            .toList()
          ..shuffle(_rng);
    if (_deckCycle.isEmpty) {
      _deckCycle = [...widget.words]..shuffle(_rng);
    }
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

    final seenAnswers = {aligned.answer.trim().toLowerCase()};
    final distractorPool = <String>[];
    for (final w in widget.words) {
      final ans = w.alignedForPair(widget.pair, swapped: widget.swapped).answer;
      final normalized = ans.trim().toLowerCase();
      if (normalized.isNotEmpty && seenAnswers.add(normalized)) {
        distractorPool.add(ans);
      }
    }
    distractorPool.shuffle(_rng);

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

    _nextQuestionTimer?.cancel();
    _nextQuestionTimer = Timer(const Duration(milliseconds: 480), () {
      if (!mounted || _finished) return;
      setState(_buildNextQuestion);
    });
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = _sprintDurationSeconds - _secondsLeft;

    return Scaffold(
      appBar: AppBar(title: const Text('Tezkor test')),
      body: _finished
          ? GameSummaryView(
              title: 'Tezkor test',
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
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                GameProgressHeader(
                  label: 'Sprint vaqti',
                  progress: _secondsLeft / _sprintDurationSeconds,
                  value: '00:${_secondsLeft.toString().padLeft(2, '0')}',
                  color: _secondsLeft <= 10
                      ? AppTheme.tertiary
                      : AppTheme.primary,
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
                      icon: Icons.check_circle_outline_rounded,
                      label: 'To‘g‘ri',
                      value: '$_correctCount/$_answeredCount',
                      color: AppTheme.secondary,
                    ),
                    const SizedBox(width: 8),
                    GameStatPill(
                      icon: Icons.local_fire_department_rounded,
                      label: 'Seriya',
                      value: '${_streak}x',
                      color: AppTheme.hardWordColor,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                GamePromptCard(
                  prompt: _question.prompt,
                  note: _question.word.extraNote.isEmpty
                      ? null
                      : _question.word.extraNote,
                ),
                const SizedBox(height: 20),
                const Text(
                  'TO‘G‘RI JAVOBNI TANLANG',
                  style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                ...List.generate(_question.options.length, (i) {
                  final option = _question.options[i];
                  return GameAnswerOption(
                    text: option,
                    index: i,
                    locked: _locked,
                    correct: option == _question.correctAnswer,
                    chosen: _chosenOptionIndex == i,
                    onTap: () => _selectOption(i),
                  );
                }),
              ],
            ),
    );
  }
}
