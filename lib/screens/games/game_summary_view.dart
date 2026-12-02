import 'package:material_ui/material_ui.dart';

import '../../models/language_pair.dart';
import '../../models/word_entry.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';

/// Shared completion summary screen across all three vocabulary games.
class GameSummaryView extends StatelessWidget {
  const GameSummaryView({
    super.key,
    required this.title,
    required this.score,
    required this.correctCount,
    required this.totalCount,
    required this.durationSeconds,
    required this.missedWords,
    required this.pair,
    required this.swapped,
    required this.controller,
    required this.onPlayAgain,
  });

  final String title;
  final int score;
  final int correctCount;
  final int totalCount;
  final int durationSeconds;
  final List<WordEntry> missedWords;
  final LanguagePair pair;
  final bool swapped;
  final AppController controller;
  final VoidCallback onPlayAgain;

  @override
  Widget build(BuildContext context) {
    final accuracy = totalCount == 0
        ? 0
        : ((correctCount / totalCount) * 100).round().clamp(0, 100);
    final uniqueMissed = <int, WordEntry>{};
    for (final w in missedWords) {
      uniqueMissed[w.id ?? identityHashCode(w)] = w;
    }

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final latestById = {
          for (final w in controller.allWords)
            if (w.id != null) w.id!: w,
        };

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF0B424F), Color(0xFF14748B)],
                ),
                borderRadius: BorderRadius.circular(26),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primary.withValues(alpha: 0.18),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: const Icon(
                      Icons.emoji_events_rounded,
                      size: 33,
                      color: Color(0xFFFFD78C),
                    ),
                  ),
                  const SizedBox(height: 13),
                  Text(
                    '$title yakunlandi!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    accuracy >= 80
                        ? 'Zo‘r natija! Shu tempda davom eting.'
                        : 'Yaxshi mashq bo‘ldi. Yana bir bor urinib ko‘ring.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      _MetricTile(label: 'Ball', value: '$score'),
                      _MetricTile(
                        label: 'To‘g‘ri',
                        value: '$correctCount/$totalCount',
                      ),
                      _MetricTile(label: 'Aniqlik', value: '$accuracy%'),
                      _MetricTile(label: 'Vaqt', value: '${durationSeconds}s'),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.48),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          child: const Text('Orqaga'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: onPlayAgain,
                          icon: const Icon(Icons.replay_rounded, size: 18),
                          label: const Text('Yana o‘ynash'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppTheme.primary,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (uniqueMissed.isNotEmpty) ...[
              const SizedBox(height: 22),
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppTheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.replay_circle_filled_rounded,
                      size: 19,
                      color: AppTheme.tertiary,
                    ),
                  ),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text(
                      'Yana bir bor ko‘rib chiqing',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    '${uniqueMissed.length} ta',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...uniqueMissed.values.map((orig) {
                final current = latestById[orig.id] ?? orig;
                final aligned = current.alignedForPair(pair, swapped: swapped);
                final isHard = current.status == WordStatus.hard;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 4,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppTheme.tertiary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                aligned.prompt,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                aligned.answer,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: isHard
                              ? 'Qiyin so‘zlardan olish'
                              : 'Qiyin so‘zlarga qo‘shish',
                          onPressed: current.id == null
                              ? null
                              : () => controller.setWordStatus(
                                  current.id!,
                                  isHard ? WordStatus.newWord : WordStatus.hard,
                                ),
                          style: IconButton.styleFrom(
                            backgroundColor: isHard
                                ? AppTheme.tertiaryContainer
                                : AppTheme.surfaceContainerLow,
                          ),
                          icon: Icon(
                            isHard
                                ? Icons.bookmark_added_rounded
                                : Icons.bookmark_add_outlined,
                            size: 20,
                            color: isHard
                                ? AppTheme.tertiary
                                : AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ],
        );
      },
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
        ],
      ),
    );
  }
}
