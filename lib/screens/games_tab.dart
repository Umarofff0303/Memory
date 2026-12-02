import 'package:material_ui/material_ui.dart';

import '../models/language_pair.dart';
import '../models/word_entry.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'games/fast_match_game.dart';
import 'games/fill_blank_game.dart';
import 'games/meteor_blast_game.dart';
import 'games/test_sprint_game.dart';

/// Practice hub for the saved vocabulary games.
class GamesTab extends StatefulWidget {
  const GamesTab({
    super.key,
    required this.controller,
    this.initialDeckId,
    this.selectionRequest = 0,
  });

  final AppController controller;
  final int? initialDeckId;
  final int selectionRequest;

  @override
  State<GamesTab> createState() => _GamesTabState();
}

class _GamesTabState extends State<GamesTab> {
  int? _selectedDeckId;
  bool _onlyHardAndNew = false;
  bool _swappedDirection = false;

  @override
  void initState() {
    super.initState();
    _selectedDeckId = widget.initialDeckId;
  }

  @override
  void didUpdateWidget(covariant GamesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectionRequest != widget.selectionRequest) {
      _selectedDeckId = widget.initialDeckId;
    }
  }

  int? _effectiveDeckId() {
    if (_selectedDeckId == null) return null;
    final exists = widget.controller.decks.any((d) => d.id == _selectedDeckId);
    return exists ? _selectedDeckId : null;
  }

  List<WordEntry> _filteredPool() {
    var pool = widget.controller.activePairWords;
    final deckId = _effectiveDeckId();
    if (deckId != null) {
      pool = pool.where((w) => w.deckId == deckId).toList();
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
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => builder(pool)));
  }

  void _launchMeteorBlast(
    BuildContext context, {
    required LanguagePair pair,
    required AppController controller,
  }) {
    final pool = _filteredPool();
    final distinctTranslations = pool
        .map(
          (word) => word
              .alignedForPair(pair, swapped: _swappedDirection)
              .answer
              .trim()
              .toLowerCase(),
        )
        .where((answer) => answer.isNotEmpty)
        .toSet()
        .length;
    if (distinctTranslations < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bu o‘yin uchun tarjimasi har xil bo‘lgan kamida 2 ta so‘z kerak.',
          ),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MeteorBlastGameScreen(
          words: pool,
          pair: pair,
          swapped: _swappedDirection,
          controller: controller,
        ),
      ),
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
    final selectedDeckId = _effectiveDeckId();
    final deckFilterLabel = selectedDeckId == null
        ? 'Barcha to‘plamlar'
        : ctrl.decks.firstWhere((deck) => deck.id == selectedDeckId).title;
    final distinctAnswers = pool
        .map(
          (word) => word
              .alignedForPair(pair, swapped: _swappedDirection)
              .answer
              .trim()
              .toLowerCase(),
        )
        .where((answer) => answer.isNotEmpty)
        .toSet()
        .length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'O‘yin tanlang',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.onSurface,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${pair.displayLabel} · ${pool.length} ta so‘z',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppTheme.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bolt_rounded, color: AppTheme.primary, size: 17),
                  SizedBox(width: 4),
                  Text(
                    '4 mashq',
                    style: TextStyle(
                      color: AppTheme.onPrimarySoft,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: ExpansionTile(
            leading: const Icon(Icons.tune_rounded, color: AppTheme.primary),
            title: const Text(
              'To‘plam va filtrlar',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '$deckFilterLabel · ${_onlyHardAndNew ? 'yangi va qiyin' : 'barcha so‘zlar'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            children: [
              if (ctrl.decks.isNotEmpty) ...[
                DropdownButtonFormField<int?>(
                  isExpanded: true,
                  initialValue: _effectiveDeckId(),
                  decoration: const InputDecoration(
                    labelText: 'So‘zlar to‘plami',
                    prefixIcon: Icon(Icons.folder_open_rounded, size: 20),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text(
                        'Barcha to‘plamlar',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ...ctrl.decks.map(
                      (deck) => DropdownMenuItem<int?>(
                        value: deck.id,
                        child: Text(
                          deck.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() => _selectedDeckId = value),
                ),
                const SizedBox(height: 8),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () =>
                      setState(() => _swappedDirection = !_swappedDirection),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 19),
                  label: Text(
                    'Yo‘nalish: $directionLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilterChip(
                  avatar: Icon(
                    _onlyHardAndNew
                        ? Icons.filter_alt_rounded
                        : Icons.filter_alt_outlined,
                    size: 17,
                  ),
                  label: const Text('Yangi va qiyin so‘zlar'),
                  selected: _onlyHardAndNew,
                  onSelected: (value) =>
                      setState(() => _onlyHardAndNew = value),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.12,
          children: [
            _GameModeCard(
              title: 'Meteor portlashi',
              subtitle: 'To‘g‘ri tarjimani tanlang',
              icon: Icons.rocket_launch_rounded,
              color: const Color(0xFF7969FF),
              isFeatured: true,
              enabled: distinctAnswers >= 2,
              disabledMessage: '2 xil tarjima kerak',
              onPlay: () =>
                  _launchMeteorBlast(context, pair: pair, controller: ctrl),
            ),
            _GameModeCard(
              title: 'Xotira kartalari',
              subtitle: 'Juftlarini toping',
              icon: Icons.grid_view_rounded,
              color: const Color(0xFF0F7180),
              enabled: pool.length >= 2,
              disabledMessage: '2 ta so‘z kerak',
              onPlay: () => _launchGame(
                context,
                minWords: 2,
                builder: (words) => FastMatchGameScreen(
                  words: words,
                  pair: pair,
                  swapped: _swappedDirection,
                  controller: ctrl,
                ),
              ),
            ),
            _GameModeCard(
              title: 'Tezkor test',
              subtitle: '60 soniyada javob bering',
              icon: Icons.bolt_rounded,
              color: const Color(0xFFC25A32),
              enabled: pool.length >= 2,
              disabledMessage: '2 ta so‘z kerak',
              onPlay: () => _launchGame(
                context,
                minWords: 2,
                builder: (words) => TestSprintGameScreen(
                  words: words,
                  pair: pair,
                  swapped: _swappedDirection,
                  controller: ctrl,
                ),
              ),
            ),
            _GameModeCard(
              title: 'Yoddan yozish',
              subtitle: 'Tarjimani eslab yozing',
              icon: Icons.edit_rounded,
              color: const Color(0xFF347755),
              enabled: pool.isNotEmpty,
              disabledMessage: 'Kamida 1 ta so‘z kerak',
              onPlay: () => _launchGame(
                context,
                minWords: 1,
                builder: (words) => FillBlankGameScreen(
                  words: words,
                  pair: pair,
                  swapped: _swappedDirection,
                  controller: ctrl,
                ),
              ),
            ),
          ],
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
    required this.enabled,
    required this.disabledMessage,
    required this.onPlay,
    this.isFeatured = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool enabled;
  final String disabledMessage;
  final VoidCallback onPlay;
  final bool isFeatured;

  @override
  Widget build(BuildContext context) {
    final foreground = isFeatured ? Colors.white : AppTheme.onSurface;
    final secondaryForeground = isFeatured
        ? const Color(0xFFDAD6FF)
        : AppTheme.onSurfaceVariant;

    return Material(
      color: isFeatured ? const Color(0xFF1B1742) : Colors.white,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: InkWell(
        onTap: enabled ? onPlay : null,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(
              color: isFeatured
                  ? const Color(0xFF393364)
                  : AppTheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isFeatured ? color : color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: isFeatured ? Colors.white : color,
                  size: 22,
                ),
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: foreground,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                enabled ? subtitle : disabledMessage,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: enabled ? secondaryForeground : AppTheme.outline,
                  fontSize: 11.5,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      enabled ? 'Boshlash' : 'So‘z qo‘shing',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: enabled
                            ? (isFeatured ? const Color(0xFFFFD166) : color)
                            : AppTheme.outline,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    enabled
                        ? Icons.arrow_forward_rounded
                        : Icons.lock_outline_rounded,
                    color: enabled
                        ? (isFeatured ? const Color(0xFFFFD166) : color)
                        : AppTheme.outline,
                    size: 17,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
