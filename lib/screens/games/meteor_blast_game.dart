import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models/language_pair.dart';
import '../../models/word_entry.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import 'game_summary_view.dart';

/// Timed, visual translation game: choose the answer to blast each meteor.
class MeteorBlastGameScreen extends StatefulWidget {
  const MeteorBlastGameScreen({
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
  State<MeteorBlastGameScreen> createState() => _MeteorBlastGameScreenState();
}

class _BlastQuestion {
  const _BlastQuestion({
    required this.word,
    required this.prompt,
    required this.answer,
    required this.options,
  });

  final WordEntry word;
  final String prompt;
  final String answer;
  final List<String> options;
}

class _MeteorBlastGameScreenState extends State<MeteorBlastGameScreen> {
  static const int _durationSeconds = 60;
  static const Color _space = Color(0xFF10102E);

  final Random _rng = Random();
  late List<WordEntry> _wordCycle;
  late _BlastQuestion _question;

  int _cycleIndex = 0;
  int _secondsLeft = _durationSeconds;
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
    _startGame();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startGame() {
    _countdownTimer?.cancel();
    _wordCycle =
        widget.words
            .where(
              (word) => word
                  .alignedForPair(widget.pair, swapped: widget.swapped)
                  .answer
                  .trim()
                  .isNotEmpty,
            )
            .toList()
          ..shuffle(_rng);
    _cycleIndex = 0;
    _secondsLeft = _durationSeconds;
    _score = 0;
    _correctCount = 0;
    _answeredCount = 0;
    _streak = 0;
    _chosenOptionIndex = null;
    _locked = false;
    _finished = false;
    _missed.clear();
    _createQuestion();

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

  void _createQuestion() {
    if (_cycleIndex >= _wordCycle.length) {
      _wordCycle.shuffle(_rng);
      _cycleIndex = 0;
    }
    final word = _wordCycle[_cycleIndex++];
    final aligned = word.alignedForPair(widget.pair, swapped: widget.swapped);
    final seenAnswers = {aligned.answer.trim().toLowerCase()};
    final distractors = <String>[];
    for (final entry in widget.words) {
      final answer = entry
          .alignedForPair(widget.pair, swapped: widget.swapped)
          .answer;
      final normalized = answer.trim().toLowerCase();
      if (normalized.isNotEmpty && seenAnswers.add(normalized)) {
        distractors.add(answer);
      }
    }
    distractors.shuffle(_rng);
    final options = [aligned.answer, ...distractors.take(3)]..shuffle(_rng);
    _question = _BlastQuestion(
      word: word,
      prompt: aligned.prompt,
      answer: aligned.answer,
      options: options,
    );
    _chosenOptionIndex = null;
    _locked = false;
  }

  void _chooseAnswer(int index) {
    if (_locked || _finished) return;
    final correct = _question.options[index] == _question.answer;
    setState(() {
      _locked = true;
      _chosenOptionIndex = index;
      _answeredCount++;
      if (correct) {
        _correctCount++;
        _streak++;
        _score += 10 + min(_streak, 5) * 3;
      } else {
        _streak = 0;
        _missed.add(_question.word);
      }
    });
  }

  void _nextQuestion() {
    if (_finished) return;
    setState(_createQuestion);
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = _durationSeconds - _secondsLeft;
    return Scaffold(
      backgroundColor: _finished ? AppTheme.background : _space,
      appBar: AppBar(
        title: const Text('Meteor portlashi'),
        backgroundColor: _space,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          if (!_finished)
            const Positioned.fill(
              child: CustomPaint(painter: _StarfieldPainter()),
            ),
          if (_finished)
            GameSummaryView(
              title: 'Meteor portlashi',
              score: _score,
              correctCount: _correctCount,
              totalCount: _answeredCount,
              durationSeconds: elapsed,
              missedWords: _missed,
              pair: widget.pair,
              swapped: widget.swapped,
              controller: widget.controller,
              onPlayAgain: () => setState(_startGame),
            )
          else
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Row(
                  children: [
                    _BlastStat(
                      icon: Icons.stars_rounded,
                      label: 'BALL',
                      value: '$_score',
                      tint: const Color(0xFFFFD166),
                    ),
                    const SizedBox(width: 9),
                    _BlastStat(
                      icon: Icons.check_circle_rounded,
                      label: 'TOPILDI',
                      value: '$_correctCount',
                      tint: const Color(0xFF79F2C0),
                    ),
                    const SizedBox(width: 9),
                    _BlastStat(
                      icon: Icons.timer_rounded,
                      label: 'VAQT',
                      value: '00:${_secondsLeft.toString().padLeft(2, '0')}',
                      tint: _secondsLeft <= 10
                          ? const Color(0xFFFF6B7A)
                          : const Color(0xFF9C8CFF),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _BlastProgress(
                  progress: _secondsLeft / _durationSeconds,
                  streak: _streak,
                ),
                const SizedBox(height: 18),
                _MeteorPrompt(
                  prompt: _question.prompt,
                  note: _question.word.extraNote,
                ),
                const SizedBox(height: 16),
                const Text(
                  'METEORITNI TO‘G‘RI TARJIMA BILAN PORTLATING',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFFB9B7D9),
                    fontSize: 10,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _question.options.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.32,
                  ),
                  itemBuilder: (context, index) {
                    final option = _question.options[index];
                    return _MeteorOption(
                      text: option,
                      index: index,
                      isCorrect: option == _question.answer,
                      chosen: _chosenOptionIndex == index,
                      locked: _locked,
                      onTap: () => _chooseAnswer(index),
                    );
                  },
                ),
                if (_locked) ...[
                  const SizedBox(height: 14),
                  _BlastFeedback(
                    correct:
                        _question.options[_chosenOptionIndex!] ==
                        _question.answer,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: _nextQuestion,
                      icon: const Icon(Icons.rocket_launch_rounded, size: 19),
                      label: const Text('Keyingi meteor'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF7969FF),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(17),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _BlastStat extends StatelessWidget {
  const _BlastStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.tint,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF211F48),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Icon(icon, color: tint, size: 19),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Color(0xFFB9B7D9),
                      fontSize: 8,
                      letterSpacing: 0.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BlastProgress extends StatelessWidget {
  const _BlastProgress({required this.progress, required this.streak});

  final double progress;
  final int streak;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0).toDouble(),
              minHeight: 7,
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              color: const Color(0xFF9C8CFF),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          streak >= 2 ? '🔥 ${streak}x' : '60 soniya',
          style: const TextStyle(
            color: Color(0xFFFFD166),
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _MeteorPrompt extends StatelessWidget {
  const _MeteorPrompt({required this.prompt, required this.note});

  final String prompt;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 164),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5033A8), Color(0xFF2C58B8)],
        ),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x44322685),
            blurRadius: 25,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: 0,
            top: 4,
            child: Icon(
              Icons.rocket_launch_rounded,
              size: 46,
              color: Colors.white.withValues(alpha: 0.2),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: Color(0xFFFFD166),
                  ),
                  SizedBox(width: 6),
                  Text(
                    'TARJIMANI TOPING',
                    style: TextStyle(
                      color: Color(0xFFE0D8FF),
                      fontSize: 10,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              if (note.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFE0D8FF),
                    fontSize: 11,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                prompt,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 29,
                  height: 1.12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MeteorOption extends StatelessWidget {
  const _MeteorOption({
    required this.text,
    required this.index,
    required this.isCorrect,
    required this.chosen,
    required this.locked,
    required this.onTap,
  });

  final String text;
  final int index;
  final bool isCorrect;
  final bool chosen;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final correctReveal = locked && isCorrect;
    final wrongReveal = locked && chosen && !isCorrect;
    final colors = correctReveal
        ? const [Color(0xFF0F8C76), Color(0xFF18B88C)]
        : wrongReveal
        ? const [Color(0xFFC03C69), Color(0xFFE45A64)]
        : const [Color(0xFF36316F), Color(0xFF493F91)];
    final icon = correctReveal
        ? Icons.check_circle_rounded
        : wrongReveal
        ? Icons.close_rounded
        : Icons.public_rounded;

    return AnimatedScale(
      scale: correctReveal ? 1.025 : 1,
      duration: const Duration(milliseconds: 220),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: locked ? null : onTap,
          borderRadius: BorderRadius.circular(20),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: (correctReveal || wrongReveal)
                    ? Colors.white.withValues(alpha: 0.72)
                    : Colors.white.withValues(alpha: 0.14),
                width: correctReveal || wrongReveal ? 1.7 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: correctReveal
                      ? const Color(0x6633E5B0)
                      : wrongReveal
                      ? const Color(0x66FF5277)
                      : const Color(0x33202060),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, color: const Color(0xFFFFD166), size: 20),
                      const SizedBox(width: 6),
                      Text(
                        String.fromCharCode(65 + index),
                        style: const TextStyle(
                          color: Color(0xFFFFD166),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Flexible(
                    child: Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BlastFeedback extends StatelessWidget {
  const _BlastFeedback({required this.correct});

  final bool correct;

  @override
  Widget build(BuildContext context) {
    final color = correct ? const Color(0xFF79F2C0) : const Color(0xFFFF8E9B);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(
            correct ? Icons.bolt_rounded : Icons.refresh_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              correct
                  ? 'Ajoyib! Meteor parchalanib ketdi.'
                  : 'Bu safar meteor qochib qoldi.',
              style: TextStyle(
                color: color,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StarfieldPainter extends CustomPainter {
  const _StarfieldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(17);
    final starPaint = Paint()..color = const Color(0xFFB9B7D9);
    for (var i = 0; i < 70; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final radius = random.nextDouble() * 1.3 + 0.3;
      starPaint.color = const Color(0xFFB9B7D9)
          .withValues(alpha: random.nextDouble() * 0.46 + 0.12);
      canvas.drawCircle(Offset(x, y), radius, starPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
