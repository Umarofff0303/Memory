import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models/language_pair.dart';
import '../../models/word_entry.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import 'game_summary_view.dart';
import 'game_ui.dart';

/// Flip vocabulary cards and find each prompt/translation pair.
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

class _MemoryCard {
  const _MemoryCard({
    required this.word,
    required this.text,
    required this.isPrompt,
  });

  final WordEntry word;
  final String text;
  final bool isPrompt;
}

class _FastMatchGameScreenState extends State<FastMatchGameScreen> {
  final Random _rng = Random();
  late List<List<WordEntry>> _rounds;
  late List<_MemoryCard> _cards;
  int _roundIndex = 0;
  final Set<int> _matchedCards = {};
  final Set<int> _wrongCards = {};
  final List<int> _selectedCards = [];

  int _score = 0;
  int _attempts = 0;
  int _correctMatches = 0;
  int _streak = 0;
  int _elapsedSeconds = 0;
  bool _finished = false;
  final List<WordEntry> _missed = [];
  Timer? _clockTimer;
  Timer? _flashTimer;
  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
    _startNewGame();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _flashTimer?.cancel();
    _advanceTimer?.cancel();
    super.dispose();
  }

  void _startNewGame() {
    _clockTimer?.cancel();
    _flashTimer?.cancel();
    _advanceTimer?.cancel();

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
    final words = _rounds[index];
    _cards = [];
    for (final word in words) {
      final aligned = word.alignedForPair(widget.pair, swapped: widget.swapped);
      _cards
        ..add(_MemoryCard(word: word, text: aligned.prompt, isPrompt: true))
        ..add(_MemoryCard(word: word, text: aligned.answer, isPrompt: false));
    }
    _cards.shuffle(_rng);
    _matchedCards.clear();
    _wrongCards.clear();
    _selectedCards.clear();
  }

  void _tapCard(int index) {
    if (_finished ||
        _matchedCards.contains(index) ||
        _selectedCards.contains(index) ||
        _selectedCards.length >= 2) {
      return;
    }

    setState(() {
      _selectedCards.add(index);
      if (_selectedCards.length == 2) {
        _checkSelectedPair();
      }
    });
  }

  void _checkSelectedPair() {
    final firstIndex = _selectedCards[0];
    final secondIndex = _selectedCards[1];
    final firstWord = _cards[firstIndex].word;
    final secondWord = _cards[secondIndex].word;
    _attempts++;

    final isMatch =
        identical(firstWord, secondWord) ||
        (firstWord.id != null && firstWord.id == secondWord.id);
    if (isMatch) {
      _streak++;
      _correctMatches++;
      _score += 10 + min(_streak, 5) * 2;
      _matchedCards.addAll(_selectedCards);
      _selectedCards.clear();

      if (_matchedCards.length >= _cards.length) {
        _advanceTimer?.cancel();
        _advanceTimer = Timer(const Duration(milliseconds: 420), () {
          if (!mounted || _finished) return;
          if (_roundIndex + 1 < _rounds.length) {
            setState(() {
              _roundIndex++;
              _loadRound(_roundIndex);
            });
          } else {
            setState(() {
              _finished = true;
              _clockTimer?.cancel();
            });
          }
        });
      }
    } else {
      _streak = 0;
      _missed.add(firstWord);
      _wrongCards.addAll(_selectedCards);
      _flashTimer?.cancel();
      _flashTimer = Timer(const Duration(milliseconds: 750), () {
        if (!mounted) return;
        setState(() {
          _wrongCards.clear();
          _selectedCards.clear();
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalPairs = _rounds.fold<int>(
      0,
      (total, round) => total + round.length,
    );
    final completedPairs =
        _rounds
            .take(_roundIndex)
            .fold<int>(0, (total, round) => total + round.length) +
        _matchedCards.length ~/ 2;

    return Scaffold(
      appBar: AppBar(title: const Text('Xotira kartalari')),
      body: _finished
          ? GameSummaryView(
              title: 'Xotira kartalari',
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
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GameStatPill(
                        icon: Icons.timer_outlined,
                        label: 'Vaqt',
                        value: '${_elapsedSeconds}s',
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 8),
                      GameStatPill(
                        icon: Icons.check_circle_outline_rounded,
                        label: 'Topildi',
                        value: '$completedPairs/$totalPairs',
                        color: AppTheme.secondary,
                      ),
                      const SizedBox(width: 8),
                      GameStatPill(
                        icon: Icons.stars_rounded,
                        label: 'Ball',
                        value: '$_score',
                        color: AppTheme.tertiary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  GameProgressHeader(
                    label: 'Bosqich ${_roundIndex + 1} / ${_rounds.length}',
                    progress: totalPairs == 0 ? 0 : completedPairs / totalPairs,
                    value:
                        '${_matchedCards.length ~/ 2}/${_cards.length ~/ 2} juft',
                  ),
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      Icon(
                        Icons.touch_app_rounded,
                        size: 16,
                        color: AppTheme.onSurfaceVariant,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Kartalarni ochib, so‘z va tarjima juftini toping.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_streak >= 2) ...[
                    const SizedBox(height: 9),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.secondarySoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '🔥  $_streak ketma-ket',
                          style: const TextStyle(
                            color: AppTheme.secondary,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Expanded(
                    child: GridView.builder(
                      itemCount: _cards.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 1.42,
                          ),
                      itemBuilder: (context, index) {
                        final revealed =
                            _matchedCards.contains(index) ||
                            _selectedCards.contains(index);
                        return _MemoryCardTile(
                          text: _cards[index].text,
                          isPrompt: _cards[index].isPrompt,
                          revealed: revealed,
                          matched: _matchedCards.contains(index),
                          wrong: _wrongCards.contains(index),
                          onTap: () => _tapCard(index),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _MemoryCardTile extends StatelessWidget {
  const _MemoryCardTile({
    required this.text,
    required this.isPrompt,
    required this.revealed,
    required this.matched,
    required this.wrong,
    required this.onTap,
  });

  final String text;
  final bool isPrompt;
  final bool revealed;
  final bool matched;
  final bool wrong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final background = matched
        ? AppTheme.secondarySoft
        : wrong
        ? AppTheme.tertiaryContainer
        : revealed
        ? Colors.white
        : null;
    final borderColor = matched
        ? AppTheme.secondary
        : wrong
        ? AppTheme.tertiary
        : revealed
        ? AppTheme.primary
        : Colors.transparent;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        gradient: revealed
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0F5C6E), Color(0xFF14748B)],
              ),
        color: background,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: borderColor, width: revealed ? 1.6 : 1),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: matched ? null : onTap,
          borderRadius: BorderRadius.circular(19),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 170),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(scale: animation, child: child),
            ),
            child: revealed
                ? Padding(
                    key: const ValueKey('front'),
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isPrompt
                              ? Icons.translate_rounded
                              : Icons.language_rounded,
                          key: const ValueKey('side'),
                          color: matched
                              ? AppTheme.secondary
                              : AppTheme.primary,
                          size: 17,
                        ),
                        const SizedBox(height: 5),
                        Flexible(
                          child: Text(
                            text,
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: matched
                                  ? AppTheme.secondary
                                  : AppTheme.onSurface,
                              fontSize: 12.5,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : const Column(
                    key: ValueKey('back'),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 24,
                        color: Color(0xFFBDE9E7),
                      ),
                      SizedBox(height: 7),
                      Text(
                        'Ochish',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
