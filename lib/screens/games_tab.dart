import 'package:material_ui/material_ui.dart';

import '../models/word_entry.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'games/fast_match_game.dart';
import 'games/fill_blank_game.dart';
import 'games/test_sprint_game.dart';

/// "O‘yin" tab: configure word pool and launch Tezkor juftlik, Test sprint, or Bo‘sh joyni to‘ldir.
class GamesTab extends StatefulWidget {
  const GamesTab({super.key, required this.controller});

  final AppController controller;

  @override
  State<GamesTab> createState() => _GamesTabState();
}

class _GamesTabState extends State<GamesTab> {
  int? _selectedDeckId;
  bool _onlyHardAndNew = false;
  bool _swappedDirection = false;

  List<WordEntry> _filteredPool() {
    var pool = widget.controller.activePairWords;
    if (_selectedDeckId != null) {
      pool = pool.where((w) => w.deckId == _selectedDeckId).toList();
    }
    if (_onlyHardAndNew) {
      pool = pool
          .where(
            (w) =>
                w.status == WordStatus.hard || w.status == WordStatus.newWord,
          )
          .toList();
    }
    return pool;
  }

  void _launchGame(
    BuildContext context, {
    required int minWords,
    required Widget Function(List<WordEntry> pool) builder,
  }) {
    final pool = _filteredPool();
    if (pool.length < minWords) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Bu o‘yin uchun kamida $minWords ta so‘z kerak (hozir ${pool.length} ta).',
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => builder(pool)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final pair = ctrl.selectedPair;
    final pool = _filteredPool();

    final directionLabel = _swappedDirection
        ? '${pair.targetDisplayName} → ${pair.sourceDisplayName}'
        : '${pair.sourceDisplayName} → ${pair.targetDisplayName}';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mashq sozlamalari',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                if (ctrl.decks.isNotEmpty)
                  DropdownButtonFormField<int?>(
                    initialValue: _selectedDeckId != null &&
                            ctrl.decks.any((d) => d.id == _selectedDeckId)
                        ? _selectedDeckId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'To‘plam',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Barcha to‘plamlar'),
                      ),
                      ...ctrl.decks.map(
                        (d) => DropdownMenuItem<int?>(
                          value: d.id,
                          child: Text(d.title),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _selectedDeckId = v),
                  ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('Faqat qiyin va yangi'),
                      selected: _onlyHardAndNew,
                      onSelected: (v) => setState(() => _onlyHardAndNew = v),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.swap_horiz_rounded, size: 18),
                      label: Text(directionLabel),
                      onPressed: () {
                        setState(() => _swappedDirection = !_swappedDirection);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Tayyor so‘zlar soni: ${pool.length} ta (${pair.displayLabel})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _GameModeCard(
          title: 'Tezkor juftlik',
          subtitle:
              'So‘z va tarjimalarni tezkor moslashtiring. Diqqat va tezlik mashqi.',
          icon: Icons.compare_arrows_rounded,
          color: AppTheme.primary,
          requirement: 'Kamida 2 ta so‘z',
          onPlay: () => _launchGame(
            context,
            minWords: 2,
            builder: (p) => FastMatchGameScreen(
              words: p,
              pair: pair,
              swapped: _swappedDirection,
              controller: ctrl,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _GameModeCard(
          title: 'Test sprint',
          subtitle:
              '60 soniyali tezkor 4 variantli test. Seriya bilan ko‘proq ball to‘plang.',
          icon: Icons.bolt_rounded,
          color: AppTheme.hardWordColor,
          requirement: 'Kamida 2 ta so‘z',
          onPlay: () => _launchGame(
            context,
            minWords: 2,
            builder: (p) => TestSprintGameScreen(
              words: p,
              pair: pair,
              swapped: _swappedDirection,
              controller: ctrl,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _GameModeCard(
          title: 'Bo‘sh joyni to‘ldir',
          subtitle:
              'Tarjimani eslab yozing. Zarur bo‘lsa harf yordamidan foydalaning.',
          icon: Icons.edit_note_rounded,
          color: AppTheme.secondary,
          requirement: 'Kamida 1 ta so‘z',
          onPlay: () => _launchGame(
            context,
            minWords: 1,
            builder: (p) => FillBlankGameScreen(
              words: p,
              pair: pair,
              swapped: _swappedDirection,
              controller: ctrl,
            ),
          ),
        ),
      ],
    );
  }
}

class _GameModeCard extends StatelessWidget {
  const _GameModeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.requirement,
    required this.onPlay,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String requirement;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onPlay,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      requirement,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onPlay,
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: const Text('Boshlash'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
