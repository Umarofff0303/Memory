import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models/language_pair.dart';
import '../../models/word_entry.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import 'game_summary_view.dart';

/// "Tezkor juftlik": rapid side-by-side matching rounds of saved vocabulary pairs.
class FastMatchGameScreen extends StatefulWidget {
  const FastMatchGameScreen({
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
  State<FastMatchGameScreen> createState() => _FastMatchGameScreenState();
}

class _FastMatchGameScreenState extends State<FastMatchGameScreen> {
  final Random _rng = Random();
  late List<List<WordEntry>> _rounds;
  int _roundIndex = 0;
  List<WordEntry> _leftItems = [];
  List<WordEntry> _rightItems = [];
  final Set<int> _matchedKeys = {};
  int? _selectedLeftIdx;
  int? _selectedRightIdx;
  int? _wrongLeftIdx;
  int? _wrongRightIdx;

  int _score = 0;
  int _attempts = 0;
  int _correctMatches = 0;
  int _streak = 0;
  int _elapsedSeconds = 0;
  bool _finished = false;
  final List<WordEntry> _missed = [];
  Timer? _clockTimer;
  Timer? _flashTimer;

  @override
  void initState() {
    super.initState();
    _startNewGame();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _flashTimer?.cancel();
    super.dispose();
  }

  void _startNewGame() {
    _clockTimer?.cancel();
    _flashTimer?.cancel();

    final shuffled = [...widget.words]..shuffle(_rng);
    final selected = shuffled.take(15).toList();
    _rounds = [];
    for (var i = 0; i < selected.length; i += 5) {
      final chunk = selected.sublist(i, min(i + 5, selected.length));
      if (chunk.length >= 2) {
        _rounds.add(chunk);
      } else if (_rounds.isNotEmpty) {
        _rounds.last.addAll(chunk);
      }
    }
    if (_rounds.isEmpty && selected.isNotEmpty) {
      _rounds.add(selected);
    }

    _roundIndex = 0;
    _score = 0;
    _attempts = 0;
    _correctMatches = 0;
    _streak = 0;
    _elapsedSeconds = 0;
    _finished = false;
    _missed.clear();

    _loadRound(0);
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_finished) {
        setState(() => _elapsedSeconds++);
      }
    });
  }

  void _loadRound(int index) {
    final chunk = _rounds[index];
    _leftItems = [...chunk];
    _rightItems = [...chunk]..shuffle(_rng);
    _matchedKeys.clear();
    _selectedLeftIdx = null;
    _selectedRightIdx = null;
    _wrongLeftIdx = null;
    _wrongRightIdx = null;
  }

  void _tryPair() {
    final leftIdx = _selectedLeftIdx;
    final rightIdx = _selectedRightIdx;
    if (leftIdx == null || rightIdx == null) return;

    final leftWord = _leftItems[leftIdx];
    final rightWord = _rightItems[rightIdx];
    final leftAligned = leftWord.alignedForPair(widget.pair, swapped: widget.swapped);
    final rightAligned = rightWord.alignedForPair(widget.pair, swapped: widget.swapped);

    _attempts++;
    final isMatch = identical(leftWord, rightWord) ||
        (leftWord.id != null && leftWord.id == rightWord.id) ||
        leftAligned.answer == rightAligned.answer;

    if (isMatch) {
      _streak++;
      _correctMatches++;
      _score += 10 + min(_streak, 5) * 2;
      _matchedKeys.add(leftIdx);
      _selectedLeftIdx = null;
      _selectedRightIdx = null;

      if (_matchedKeys.length >= _leftItems.length) {
        if (_roundIndex + 1 < _rounds.length) {
          Future.delayed(const Duration(milliseconds: 300), () {
            if (!mounted) return;
            setState(() {
              _roundIndex++;
              _loadRound(_roundIndex);
            });
          });
        } else {
          _finished = true;
          _clockTimer?.cancel();
        }
      }
      setState(() {});
    } else {
      _streak = 0;
      _missed.add(leftWord);
      _wrongLeftIdx = leftIdx;
      _wrongRightIdx = rightIdx;
      _selectedLeftIdx = null;
      _selectedRightIdx = null;
      setState(() {});
      _flashTimer?.cancel();
      _flashTimer = Timer(const Duration(milliseconds: 450), () {
        if (mounted) {
          setState(() {
            _wrongLeftIdx = null;
            _wrongRightIdx = null;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tezkor juftlik'),
        actions: [
          if (!_finished)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  '${_elapsedSeconds}s • $_score ball',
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
              title: 'Tezkor juftlik',
              score: _score,
              correctCount: _correctMatches,
              totalCount: max(_attempts, _correctMatches),
              durationSeconds: _elapsedSeconds,
              missedWords: _missed,
              pair: widget.pair,
              swapped: widget.swapped,
              controller: widget.controller,
              onPlayAgain: () => setState(_startNewGame),
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Bosqich ${_roundIndex + 1} / ${_rounds.length}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const Spacer(),
                      if (_streak >= 2)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.masteredWordColor
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Seriya: ${_streak}x',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: AppTheme.masteredWordColor,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Chap va o‘ng ustundan mos juftlikni tanlang.',
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: ListView.separated(
                            itemCount: _leftItems.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, i) {
                              final isMatched = _matchedKeys.contains(i);
                              final isSelected = _selectedLeftIdx == i;
                              final isWrong = _wrongLeftIdx == i;
                              final text = _leftItems[i]
                                  .alignedForPair(
                                    widget.pair,
                                    swapped: widget.swapped,
                                  )
                                  .prompt;
                              return _MatchTile(
                                text: text,
                                matched: isMatched,
                                selected: isSelected,
                                wrong: isWrong,
                                onTap: isMatched
                                    ? null
                                    : () {
                                        setState(() => _selectedLeftIdx = i);
                                        _tryPair();
                                      },
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ListView.separated(
                            itemCount: _rightItems.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, i) {
                              final rightWord = _rightItems[i];
                              final leftIdxForRight =
                                  _leftItems.indexOf(rightWord);
                              final isMatched = leftIdxForRight >= 0 &&
                                  _matchedKeys.contains(leftIdxForRight);
                              final isSelected = _selectedRightIdx == i;
                              final isWrong = _wrongRightIdx == i;
                              final text = rightWord
                                  .alignedForPair(
                                    widget.pair,
                                    swapped: widget.swapped,
                                  )
                                  .answer;
                              return _MatchTile(
                                text: text,
                                matched: isMatched,
                                selected: isSelected,
                                wrong: isWrong,
                                onTap: isMatched
                                    ? null
                                    : () {
                                        setState(() => _selectedRightIdx = i);
                                        _tryPair();
                                      },
                              );
                            },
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

class _MatchTile extends StatelessWidget {
  const _MatchTile({
    required this.text,
    required this.matched,
    required this.selected,
    required this.wrong,
    required this.onTap,
  });

  final String text;
  final bool matched;
  final bool selected;
  final bool wrong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    Color bg = Colors.white;
    Color border = AppTheme.outlineVariant;
    Color fg = const Color(0xFF0F172A);

    if (matched) {
      bg = const Color(0xFFECFDF5);
      border = AppTheme.masteredWordColor;
      fg = const Color(0xFF065F46);
    } else if (wrong) {
      bg = const Color(0xFFFEF2F2);
      border = Colors.red.shade500;
      fg = Colors.red.shade800;
    } else if (selected) {
      bg = AppTheme.primary.withValues(alpha: 0.1);
      border = AppTheme.primary;
      fg = AppTheme.primary;
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: selected ? 1.8 : 1.2),
          ),
          alignment: Alignment.center,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: matched ? fg.withValues(alpha: 0.65) : fg,
              decoration: matched ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ),
    );
  }
}
