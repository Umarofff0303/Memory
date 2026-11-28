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
      if (w.id != null) uniqueMissed[w.id!] = w;
    }

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final latestById = {
          for (final w in controller.allWords)
            if (w.id != null) w.id!: w,
        };

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.emoji_events_rounded,
                        size: 40,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '$title yakunlandi!',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 16),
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
                            child: const Text('O‘yinlarga qaytish'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: onPlayAgain,
                            icon: const Icon(Icons.replay_rounded, size: 18),
                            label: const Text('Qayta o‘ynash'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (uniqueMissed.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text(
                'Takrorlash kerak bo‘lgan so‘zlar',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              ...uniqueMissed.values.map((orig) {
                final current = latestById[orig.id] ?? orig;
                final aligned = current.alignedForPair(pair, swapped: swapped);
                final isHard = current.status == WordStatus.hard;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      title: Text(
                        aligned.prompt,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(aligned.answer),
                      trailing: ActionChip(
                        label: Text(isHard ? 'Qiyin ✓' : 'Qiyin qilish'),
                        backgroundColor: isHard
                            ? AppTheme.hardWordColor.withValues(alpha: 0.16)
                            : null,
                        onPressed: current.id == null
                            ? null
                            : () => controller.setWordStatus(
                                  current.id!,
                                  isHard ? WordStatus.newWord : WordStatus.hard,
                                ),
                      ),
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
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}
