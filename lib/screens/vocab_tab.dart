import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/deck.dart';
import '../models/language_pair.dart';
import '../models/word_entry.dart';
import '../services/speech_service.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'import_flashcards_screen.dart';

enum _VocabViewMode { list, flashcards }

/// "Lug‘at" tab: compact mobile word cards, interactive main-screen flashcards,
/// pronunciation audio, search/filtering, and word/deck management.
class VocabTab extends StatefulWidget {
  const VocabTab({
    super.key,
    required this.controller,
    required this.onOpenSettings,
    required this.onOpenGames,
  });

  final AppController controller;
  final VoidCallback onOpenSettings;
  final ValueChanged<int> onOpenGames;

  @override
  State<VocabTab> createState() => _VocabTabState();
}

class _VocabTabState extends State<VocabTab> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _deckSearchController = TextEditingController();
  int? _selectedDeckId;
  int? _lastOpenedDeckId;
  bool _showDeckOverview = true;
  WordStatus? _selectedStatus;
  String? _selectedCategory;
  String _searchQuery = '';
  _VocabViewMode _viewMode = _VocabViewMode.list;
  int _flashcardIndex = 0;

  @override
  void dispose() {
    _searchController.dispose();
    _deckSearchController.dispose();
    super.dispose();
  }

  Future<void> _showCreateDeckDialog() async {
    final textController = TextEditingController();
    final createdTitle = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yangi to‘plam yaratish'),
        content: TextField(
          controller: textController,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'To‘plam nomi',
            hintText: 'Masalan: Kundalik iboralar',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            onPressed: () {
              final title = textController.text.trim();
              if (title.isNotEmpty) {
                Navigator.pop(ctx, title);
              }
            },
            child: const Text('Yaratish'),
          ),
        ],
      ),
    );
    textController.dispose();

    if (createdTitle != null && createdTitle.isNotEmpty) {
      final deck = await widget.controller.createDeck(createdTitle);
      if (mounted) {
        setState(() {
          _selectedDeckId = deck.id;
          _lastOpenedDeckId = deck.id;
          _showDeckOverview = false;
          _flashcardIndex = 0;
        });
      }
    }
  }

  Future<void> _showWordFormSheet({WordEntry? existing}) async {
    final ctrl = widget.controller;
    if (ctrl.decks.isEmpty) {
      await ctrl.createDeck('Mening lug‘atim');
    }
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _WordFormSheet(
        controller: ctrl,
        initialDeckId:
            existing?.deckId ?? _selectedDeckId ?? ctrl.decks.first.id!,
        existing: existing,
      ),
    );
  }

  void _openImportScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImportFlashcardsScreen(
          controller: widget.controller,
          initialDeckId: _selectedDeckId,
          onOpenSettings: widget.onOpenSettings,
        ),
      ),
    );
  }

  Future<void> _confirmDeleteWord(WordEntry word) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('So‘zni o‘chirish'),
        content: Text(
          '“${word.wordSource} ↔ ${word.wordTarget}” so‘zini o‘chirmoqchimisiz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Yo‘q'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
            child: const Text('Ha, o‘chirish'),
          ),
        ],
      ),
    );
    if (ok == true && word.id != null) {
      await widget.controller.deleteWord(word.id!);
    }
  }

  Future<void> _confirmDeleteDeck(Deck deck) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('To‘plamni o‘chirish'),
        content: Text(
          '“${deck.title}” to‘plami va uning ichidagi barcha so‘zlar o‘chiriladi. Davom etasizmi?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
            child: const Text('O‘chirish'),
          ),
        ],
      ),
    );
    if (ok == true && deck.id != null) {
      if (_lastOpenedDeckId == deck.id) {
        _lastOpenedDeckId = null;
      }
      if (_selectedDeckId == deck.id) {
        setState(() {
          _selectedDeckId = null;
          _showDeckOverview = true;
        });
      }
      await widget.controller.deleteDeck(deck.id!);
    }
  }

  Future<void> _showRenameDeckDialog(Deck deck) async {
    if (deck.id == null) return;
    final textController = TextEditingController(text: deck.title);
    final updatedTitle = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('To‘plam nomini tahrirlash'),
        content: TextField(
          controller: textController,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'To‘plam nomi'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            onPressed: () {
              final title = textController.text.trim();
              if (title.isNotEmpty) Navigator.pop(ctx, title);
            },
            child: const Text('Saqlash'),
          ),
        ],
      ),
    );
    textController.dispose();

    if (updatedTitle != null && updatedTitle.isNotEmpty) {
      await widget.controller.renameDeck(deck.id!, updatedTitle);
    }
  }

  Future<void> _showWordActionsSheet(
    WordEntry word,
    LanguagePair pair,
    int index,
  ) async {
    final aligned = word.alignedForPair(pair);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                '${aligned.prompt} — ${aligned.answer}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.style_outlined,
                color: AppTheme.primary,
              ),
              title: const Text('Flashcardda ochish'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() {
                  _flashcardIndex = index;
                  _viewMode = _VocabViewMode.flashcards;
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: AppTheme.primary),
              title: const Text('Tahrirlash'),
              onTap: () {
                Navigator.pop(ctx);
                _showWordFormSheet(existing: word);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.red,
              ),
              title: const Text(
                'O‘chirish',
                style: TextStyle(color: Colors.red),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _confirmDeleteWord(word);
              },
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  WordStatus _nextStatus(WordStatus current) {
    switch (current) {
      case WordStatus.newWord:
        return WordStatus.hard;
      case WordStatus.hard:
        return WordStatus.mastered;
      case WordStatus.mastered:
        return WordStatus.newWord;
    }
  }

  String _deckDateLabel(DateTime date) {
    const months = [
      'yanvar',
      'fevral',
      'mart',
      'aprel',
      'may',
      'iyun',
      'iyul',
      'avgust',
      'sentabr',
      'oktabr',
      'noyabr',
      'dekabr',
    ];
    final localDate = date.toLocal();
    return '${localDate.day}-${months[localDate.month - 1]}, ${localDate.year}';
  }

  Widget _buildDeckOverview(
    AppController ctrl,
    LanguagePair pair,
    List<WordEntry> pairWords,
  ) {
    final query = _deckSearchController.text.trim().toLowerCase();
    final decks = List.of(ctrl.decks)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final visibleDecks = decks.where((deck) {
      if (query.isEmpty) return true;
      final dateLabel = _deckDateLabel(deck.createdAt).toLowerCase();
      return deck.title.toLowerCase().contains(query) ||
          dateLabel.contains(query);
    }).toList();
    final recommendedDeck = _recommendedDeck(decks, pairWords);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          if (query.isEmpty && recommendedDeck != null)
            _buildRecommendedPracticeCard(recommendedDeck, pair, pairWords)
          else
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(AppTheme.featureRadius),
                border: Border.all(color: AppTheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppTheme.primarySoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.auto_stories_rounded,
                      color: AppTheme.primary,
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Qaysi to‘plamni o‘rganamiz?',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${pair.displayLabel} • ${pairWords.length} ta so‘z',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _deckSearchController,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Nomi yoki sana bo‘yicha qidirish',
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    suffixIcon: _deckSearchController.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'Tozalash',
                            onPressed: () {
                              _deckSearchController.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          )
                        : null,
                    filled: true,
                    fillColor: AppTheme.surfaceContainerLowest,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Yangi to‘plam',
                onPressed: _showCreateDeckDialog,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (visibleDecks.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.outlineVariant),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.search_off_rounded,
                    size: 36,
                    color: AppTheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ctrl.decks.isEmpty
                        ? 'Hozircha to‘plam yo‘q'
                        : 'Bu nom yoki sanada to‘plam topilmadi',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _showCreateDeckDialog,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('To‘plam yaratish'),
                  ),
                ],
              ),
            )
          else
            ...visibleDecks.map((deck) {
              final words = pairWords.where((word) => word.deckId == deck.id);
              final wordList = words.toList();
              final learned = wordList
                  .where((word) => word.status == WordStatus.mastered)
                  .length;
              final progress = wordList.isEmpty
                  ? 0.0
                  : learned / wordList.length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: AppTheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    onTap: () => setState(() {
                      _selectedDeckId = deck.id;
                      _lastOpenedDeckId = deck.id;
                      _showDeckOverview = false;
                      _selectedStatus = null;
                      _selectedCategory = null;
                      _searchController.clear();
                      _searchQuery = '';
                      _flashcardIndex = 0;
                    }),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 13, 12, 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          AppTheme.cardRadius,
                        ),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: AppTheme.primarySoft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.folder_copy_outlined,
                                  color: AppTheme.primary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      deck.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${_deckDateLabel(deck.createdAt)} • ${wordList.length} ta so‘z',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppTheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'To‘plam amallari',
                                onSelected: (action) {
                                  if (action == 'rename') {
                                    _showRenameDeckDialog(deck);
                                  } else if (action == 'delete') {
                                    _confirmDeleteDeck(deck);
                                  }
                                },
                                itemBuilder: (context) => [
                                  const PopupMenuItem(
                                    value: 'rename',
                                    child: Text('Nomini o‘zgartirish'),
                                  ),
                                  if (ctrl.decks.length > 1)
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Text('O‘chirish'),
                                    ),
                                ],
                                icon: const Icon(
                                  Icons.more_horiz_rounded,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 11),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 4,
                              backgroundColor: AppTheme.surfaceContainer,
                              color: AppTheme.secondary,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Row(
                            children: [
                              Text(
                                '$learned / ${wordList.length} yodlangan',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () => widget.onOpenGames(deck.id!),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  minimumSize: const Size(
                                    0,
                                    AppTheme.minimumTouchTarget,
                                  ),
                                  tapTargetSize: MaterialTapTargetSize.padded,
                                ),
                                icon: const Icon(
                                  Icons.extension_rounded,
                                  size: 15,
                                ),
                                label: const Text(
                                  'O‘yinlar',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Deck? _recommendedDeck(List<Deck> decks, List<WordEntry> pairWords) {
    final lastOpened = _lastOpenedDeckId;
    if (lastOpened != null) {
      for (final deck in decks) {
        if (deck.id == lastOpened &&
            pairWords.any((word) => word.deckId == deck.id)) {
          return deck;
        }
      }
    }

    Deck? recommended;
    var mostUnmastered = -1;
    for (final deck in decks) {
      final deckWords = pairWords.where((word) => word.deckId == deck.id);
      final wordCount = deckWords.length;
      if (wordCount == 0) continue;
      final unmastered = deckWords
          .where((word) => word.status != WordStatus.mastered)
          .length;
      if (unmastered > mostUnmastered) {
        recommended = deck;
        mostUnmastered = unmastered;
      }
    }
    return recommended;
  }

  Widget _buildRecommendedPracticeCard(
    Deck deck,
    LanguagePair pair,
    List<WordEntry> pairWords,
  ) {
    final deckWords = pairWords
        .where((word) => word.deckId == deck.id)
        .toList();
    final unmastered = deckWords
        .where((word) => word.status != WordStatus.mastered)
        .length;
    final isLastOpened = _lastOpenedDeckId == deck.id;
    final detail = unmastered > 0
        ? '$unmastered ta yangi yoki qiyin so‘z • ${pair.displayLabel}'
        : '${deckWords.length} ta so‘zni qayta ko‘ring • ${pair.displayLabel}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.primary,
        borderRadius: BorderRadius.circular(AppTheme.featureRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isLastOpened ? Icons.history_rounded : Icons.bolt_rounded,
                color: const Color(0xFFBDE9E7),
                size: 18,
              ),
              const SizedBox(width: 7),
              Text(
                isLastOpened ? 'OXIRGI TO‘PLAM' : 'MASHQ UCHUN TAVSIYA',
                style: const TextStyle(
                  color: Color(0xFFBDE9E7),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            deck.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            detail,
            style: const TextStyle(color: Color(0xFFE3F1F2), fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => setState(() {
                _selectedDeckId = deck.id;
                _lastOpenedDeckId = deck.id;
                _showDeckOverview = false;
                _selectedStatus = null;
                _selectedCategory = null;
                _searchController.clear();
                _searchQuery = '';
                _viewMode = _VocabViewMode.flashcards;
                _flashcardIndex = 0;
              }),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.primary,
                minimumSize: const Size.fromHeight(AppTheme.minimumTouchTarget),
              ),
              icon: const Icon(Icons.style_rounded, size: 18),
              label: Text(isLastOpened ? 'Davom ettirish' : 'Mashqni boshlash'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final pair = ctrl.selectedPair;
    final pairWords = ctrl.activePairWords;

    Deck? selectedDeck;
    for (final deck in ctrl.decks) {
      if (deck.id == _selectedDeckId) selectedDeck = deck;
    }
    if (_showDeckOverview || selectedDeck == null) {
      return _buildDeckOverview(ctrl, pair, pairWords);
    }

    final deckFiltered = _selectedDeckId == null
        ? pairWords
        : pairWords.where((w) => w.deckId == _selectedDeckId).toList();

    final categories =
        deckFiltered
            .map((w) => w.extraNote.trim())
            .where((note) => note.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

    final effectiveCategory = categories.contains(_selectedCategory)
        ? _selectedCategory
        : null;

    final newCount = deckFiltered
        .where((w) => w.status == WordStatus.newWord)
        .length;
    final hardCount = deckFiltered
        .where((w) => w.status == WordStatus.hard)
        .length;
    final masteredCount = deckFiltered
        .where((w) => w.status == WordStatus.mastered)
        .length;

    final query = _searchQuery.trim().toLowerCase();
    final filteredWords = deckFiltered.where((w) {
      if (_selectedStatus != null && w.status != _selectedStatus) return false;
      if (effectiveCategory != null &&
          w.extraNote.trim() != effectiveCategory) {
        return false;
      }
      if (query.isNotEmpty) {
        final haystack = '${w.wordSource} ${w.wordTarget} ${w.extraNote}'
            .toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList();

    final deckNames = {
      for (final d in ctrl.decks)
        if (d.id != null) d.id!: d.title,
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          // Compact mobile filter & mode bar
          Container(
            color: AppTheme.surfaceContainerLowest,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'To‘plamlar',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() {
                        _selectedDeckId = null;
                        _showDeckOverview = true;
                        _flashcardIndex = 0;
                      }),
                      icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selectedDeck.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${deckFiltered.length} ta so‘z • ${_deckDateLabel(selectedDeck.createdAt)}',
                            style: const TextStyle(
                              fontSize: 10.8,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: selectedDeck.id == null
                          ? null
                          : () => widget.onOpenGames(selectedDeck!.id!),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.extension_rounded, size: 15),
                      label: const Text(
                        'O‘yinlar',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Search + AI Import + View mode switcher
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: TextField(
                          controller: _searchController,
                          onChanged: (value) {
                            setState(() {
                              _searchQuery = value;
                              _flashcardIndex = 0;
                            });
                          },
                          style: const TextStyle(fontSize: 13.5),
                          decoration: InputDecoration(
                            hintText: 'Qidirish...',
                            hintStyle: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.onSurfaceVariant,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 18,
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.clear_rounded,
                                      size: 16,
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() {
                                        _searchQuery = '';
                                        _flashcardIndex = 0;
                                      });
                                    },
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Compact Ro'yxat / Flashcard switcher right on main page
                    Container(
                      height: 38,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ViewModeSegment(
                            icon: Icons.view_agenda_outlined,
                            label: 'Ro‘yxat',
                            selected: _viewMode == _VocabViewMode.list,
                            onTap: () =>
                                setState(() => _viewMode = _VocabViewMode.list),
                          ),
                          _ViewModeSegment(
                            icon: Icons.style_outlined,
                            label: 'Flashcard',
                            selected: _viewMode == _VocabViewMode.flashcards,
                            onTap: () => setState(
                              () => _viewMode = _VocabViewMode.flashcards,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      height: 38,
                      child: FilledButton.tonal(
                        onPressed: _openImportScreen,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(38, 38),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        child: const Icon(
                          Icons.auto_fix_high_rounded,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Compact status + optional category chips on one scrollable strip
                SizedBox(
                  height: 28,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _StatusFilterChip(
                        label: 'Barchasi (${deckFiltered.length})',
                        selected: _selectedStatus == null,
                        color: AppTheme.primary,
                        onTap: () => setState(() {
                          _selectedStatus = null;
                          _flashcardIndex = 0;
                        }),
                      ),
                      const SizedBox(width: 6),
                      _StatusFilterChip(
                        label: 'Yangi ($newCount)',
                        selected: _selectedStatus == WordStatus.newWord,
                        color: AppTheme.newWordColor,
                        onTap: () => setState(() {
                          _selectedStatus =
                              _selectedStatus == WordStatus.newWord
                              ? null
                              : WordStatus.newWord;
                          _flashcardIndex = 0;
                        }),
                      ),
                      const SizedBox(width: 6),
                      _StatusFilterChip(
                        label: 'Qiyin ($hardCount)',
                        selected: _selectedStatus == WordStatus.hard,
                        color: AppTheme.hardWordColor,
                        onTap: () => setState(() {
                          _selectedStatus = _selectedStatus == WordStatus.hard
                              ? null
                              : WordStatus.hard;
                          _flashcardIndex = 0;
                        }),
                      ),
                      const SizedBox(width: 6),
                      _StatusFilterChip(
                        label: 'Yodlangan ($masteredCount)',
                        selected: _selectedStatus == WordStatus.mastered,
                        color: AppTheme.masteredWordColor,
                        onTap: () => setState(() {
                          _selectedStatus =
                              _selectedStatus == WordStatus.mastered
                              ? null
                              : WordStatus.mastered;
                          _flashcardIndex = 0;
                        }),
                      ),
                      if (categories.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 1,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          color: AppTheme.outlineVariant,
                        ),
                        const SizedBox(width: 8),
                        ...categories.map(
                          (cat) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: _CompactPill(
                              label: '#$cat',
                              selected: effectiveCategory == cat,
                              onTap: () => setState(() {
                                _selectedCategory = effectiveCategory == cat
                                    ? null
                                    : cat;
                                _flashcardIndex = 0;
                              }),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: filteredWords.isEmpty
                ? _EmptyVocabState(
                    pair: pair,
                    hasAnyInDeck: deckFiltered.isNotEmpty,
                    onAddWord: _showWordFormSheet,
                    onImportText: _openImportScreen,
                    onResetFilters: () {
                      _searchController.clear();
                      setState(() {
                        _selectedStatus = null;
                        _selectedCategory = null;
                        _searchQuery = '';
                        _flashcardIndex = 0;
                      });
                    },
                  )
                : _viewMode == _VocabViewMode.flashcards
                ? _VocabFlashcardDeck(
                    words: filteredWords,
                    pair: pair,
                    deckNames: deckNames,
                    initialIndex: _flashcardIndex,
                    onIndexChanged: (i) => _flashcardIndex = i,
                    onStatusChanged: (word, status) {
                      if (word.id != null) {
                        ctrl.setWordStatus(word.id!, status);
                      }
                    },
                    onEditWord: (word) => _showWordFormSheet(existing: word),
                    onDeleteWord: _confirmDeleteWord,
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
                    itemCount: filteredWords.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final word = filteredWords[index];
                      return _CompactWordCard(
                        word: word,
                        pair: pair,
                        speechLanguageCode: word
                            .alignedForPair(pair)
                            .promptCode,
                        onTapOpenFlashcard: () {
                          setState(() {
                            _flashcardIndex = index;
                            _viewMode = _VocabViewMode.flashcards;
                          });
                        },
                        onLongPress: () =>
                            _showWordActionsSheet(word, pair, index),
                        onSpeak: () {
                          final aligned = word.alignedForPair(pair);
                          SpeechService.instance.speak(
                            aligned.prompt,
                            languageCode: aligned.promptCode,
                            utteranceId: 'word_${word.id}_${aligned.prompt}',
                          );
                        },
                        onCycleStatus: () {
                          if (word.id != null) {
                            ctrl.setWordStatus(
                              word.id!,
                              _nextStatus(word.status),
                            );
                          }
                        },
                        onStatusSelected: (status) {
                          if (word.id != null) {
                            ctrl.setWordStatus(word.id!, status);
                          }
                        },
                        onEdit: () => _showWordFormSheet(existing: word),
                        onDelete: () => _confirmDeleteWord(word),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: _viewMode == _VocabViewMode.list
          ? FloatingActionButton.small(
              heroTag: 'add_word_fab',
              tooltip: 'So‘z qo‘shish',
              onPressed: () => _showWordFormSheet(),
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add_rounded),
            )
          : null,
    );
  }
}

class _CompactPill extends StatelessWidget {
  const _CompactPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.primarySoft : AppTheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppTheme.primary : AppTheme.outlineVariant,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: selected ? AppTheme.primary : AppTheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewModeSegment extends StatelessWidget {
  const _ViewModeSegment({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.surfaceContainerLowest
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? AppTheme.primary : AppTheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? AppTheme.primary : AppTheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : color,
          ),
        ),
      ),
    );
  }
}

/// Compact mobile-friendly word row card (~56-64px high).
class _CompactWordCard extends StatelessWidget {
  const _CompactWordCard({
    required this.word,
    required this.pair,
    required this.speechLanguageCode,
    required this.onTapOpenFlashcard,
    required this.onLongPress,
    required this.onSpeak,
    required this.onCycleStatus,
    required this.onStatusSelected,
    required this.onEdit,
    required this.onDelete,
  });

  final WordEntry word;
  final LanguagePair pair;
  final String speechLanguageCode;
  final VoidCallback onTapOpenFlashcard;
  final VoidCallback onLongPress;
  final VoidCallback onSpeak;
  final VoidCallback onCycleStatus;
  final ValueChanged<WordStatus> onStatusSelected;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final aligned = word.alignedForPair(pair);
    final statusColor = AppTheme.colorForStatus(word.status);

    return Material(
      color: AppTheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTapOpenFlashcard,
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Row(
            children: [
              // Thin vertical status accent bar
              Container(
                width: 3.5,
                height: 34,
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              // Word + Translation stacked tightly
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            aligned.prompt,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onSurface,
                            ),
                          ),
                        ),
                        if (word.extraNote.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              word.extraNote,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      aligned.answer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.8,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              // Pronounce audio icon
              FutureBuilder<bool>(
                future: SpeechService.instance.canSpeak(speechLanguageCode),
                builder: (context, availability) {
                  if (availability.data != true) return const SizedBox.shrink();
                  return IconButton(
                    tooltip: 'Talaffuz',
                    onPressed: onSpeak,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    icon: const Icon(
                      Icons.volume_up_rounded,
                      size: 18,
                      color: AppTheme.primary,
                    ),
                  );
                },
              ),
              // 1-tap status cycle badge
              InkWell(
                onTap: onCycleStatus,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    word.status.label,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Amallar',
                padding: EdgeInsets.zero,
                iconSize: 20,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: AppTheme.onSurface,
                ),
                onSelected: (action) {
                  if (action == 'flashcard') onTapOpenFlashcard();
                  if (action == 'edit') onEdit();
                  if (action == 'delete') onDelete();
                  if (action == 'new') onStatusSelected(WordStatus.newWord);
                  if (action == 'hard') onStatusSelected(WordStatus.hard);
                  if (action == 'mastered') {
                    onStatusSelected(WordStatus.mastered);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'flashcard',
                    child: Row(
                      children: [
                        Icon(Icons.style_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Flashcardda ochish'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Tahrirlash'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'hard',
                    child: Row(
                      children: [
                        Icon(
                          Icons.local_fire_department_outlined,
                          size: 18,
                          color: AppTheme.hardWordColor,
                        ),
                        SizedBox(width: 8),
                        Text('Qiyin deb belgilash'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'mastered',
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                          color: AppTheme.masteredWordColor,
                        ),
                        SizedBox(width: 8),
                        Text('Yodlangan'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: Colors.red,
                        ),
                        SizedBox(width: 8),
                        Text('O‘chirish', style: TextStyle(color: Colors.red)),
                      ],
                    ),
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

/// Interactive main-page Flashcard study deck with 3D flip animation, swipe, and TTS.
class _VocabFlashcardDeck extends StatefulWidget {
  const _VocabFlashcardDeck({
    required this.words,
    required this.pair,
    required this.deckNames,
    required this.initialIndex,
    required this.onIndexChanged,
    required this.onStatusChanged,
    required this.onEditWord,
    required this.onDeleteWord,
  });

  final List<WordEntry> words;
  final LanguagePair pair;
  final Map<int, String> deckNames;
  final int initialIndex;
  final ValueChanged<int> onIndexChanged;
  final void Function(WordEntry word, WordStatus status) onStatusChanged;
  final ValueChanged<WordEntry> onEditWord;
  final ValueChanged<WordEntry> onDeleteWord;

  @override
  State<_VocabFlashcardDeck> createState() => _VocabFlashcardDeckState();
}

class _VocabFlashcardDeckState extends State<_VocabFlashcardDeck>
    with SingleTickerProviderStateMixin {
  late int _index;
  bool _isFlipped = false;
  bool _swappedDirection = false;
  bool _shuffled = false;
  List<WordEntry> _deckOrder = const [];
  late final AnimationController _flipCtrl;

  @override
  void initState() {
    super.initState();
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _syncDeckOrder(resetIndex: false);
    _index = widget.initialIndex.clamp(0, math.max(0, _deckOrder.length - 1));
  }

  @override
  void didUpdateWidget(covariant _VocabFlashcardDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIds = oldWidget.words.map((w) => w.id).toSet();
    final newIds = widget.words.map((w) => w.id).toSet();
    final sameWordSet =
        oldWidget.words.length == widget.words.length &&
        oldIds.length == newIds.length &&
        oldIds.containsAll(newIds);
    if (!sameWordSet || oldWidget.pair != widget.pair) {
      _syncDeckOrder(resetIndex: oldWidget.pair != widget.pair);
    } else {
      // Refresh word status or text updates in-place keeping order
      final byId = {for (final w in widget.words) w.id: w};
      _deckOrder = _deckOrder
          .map(
            (w) => (w.id != null && byId.containsKey(w.id)) ? byId[w.id]! : w,
          )
          .toList();
    }
    if (_index >= _deckOrder.length && _deckOrder.isNotEmpty) {
      _index = _deckOrder.length - 1;
    }
  }

  void _syncDeckOrder({required bool resetIndex}) {
    final copy = List<WordEntry>.from(widget.words);
    if (_shuffled) {
      copy.shuffle();
    }
    _deckOrder = copy;
    if (resetIndex) {
      _index = 0;
      _setFlipped(false);
    }
  }

  @override
  void dispose() {
    _flipCtrl.dispose();
    super.dispose();
  }

  void _setFlipped(bool flipped) {
    _isFlipped = flipped;
    if (flipped) {
      _flipCtrl.forward();
    } else {
      _flipCtrl.reverse();
    }
  }

  void _toggleFlip() {
    setState(() => _setFlipped(!_isFlipped));
  }

  void _goTo(int nextIndex) {
    if (_deckOrder.isEmpty) return;
    final clamped = nextIndex.clamp(0, _deckOrder.length - 1);
    setState(() {
      _index = clamped;
      _setFlipped(false);
    });
    widget.onIndexChanged(clamped);
  }

  void _markAndNext(WordEntry word, WordStatus status) {
    widget.onStatusChanged(word, status);
    if (_index < _deckOrder.length - 1) {
      _goTo(_index + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_deckOrder.isEmpty) return const SizedBox.shrink();

    final word = _deckOrder[_index];
    final aligned = word.alignedForPair(widget.pair);
    final frontText = _swappedDirection ? aligned.answer : aligned.prompt;
    final backText = _swappedDirection ? aligned.prompt : aligned.answer;
    final frontCode = _swappedDirection
        ? widget.pair.targetShort
        : widget.pair.sourceShort;
    final backCode = _swappedDirection
        ? widget.pair.sourceShort
        : widget.pair.targetShort;
    final frontLangIso = _swappedDirection
        ? widget.pair.targetCode
        : widget.pair.sourceCode;
    final backLangIso = _swappedDirection
        ? widget.pair.sourceCode
        : widget.pair.targetCode;

    final statusColor = AppTheme.colorForStatus(word.status);
    final deckName = widget.deckNames[word.deckId] ?? '';

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompactHeight = constraints.maxHeight < 340;
        final cardWidget = GestureDetector(
          onTap: _toggleFlip,
          onHorizontalDragEnd: (details) {
            final v = details.primaryVelocity ?? 0;
            if (v < -250 && _index < _deckOrder.length - 1) {
              _goTo(_index + 1);
            } else if (v > 250 && _index > 0) {
              _goTo(_index - 1);
            }
          },
          child: AnimatedBuilder(
            animation: _flipCtrl,
            builder: (context, _) {
              final angle = _flipCtrl.value * math.pi;
              final showBack = angle > math.pi / 2;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateY(angle),
                child: showBack
                    ? Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()..rotateY(math.pi),
                        child: _FlashcardFace(
                          isBack: true,
                          langBadge: backCode,
                          speechLanguageCode: backLangIso,
                          category: word.extraNote,
                          mainText: backText,
                          secondaryText: frontText,
                          statusLabel: word.status.label,
                          statusColor: statusColor,
                          hint: 'Oldingi tomonga qaytish uchun bosing',
                          onSpeak: () => SpeechService.instance.speak(
                            backText,
                            languageCode: backLangIso,
                            utteranceId: 'fc_back_${word.id}',
                          ),
                        ),
                      )
                    : _FlashcardFace(
                        isBack: false,
                        langBadge: frontCode,
                        speechLanguageCode: frontLangIso,
                        category: word.extraNote,
                        mainText: frontText,
                        secondaryText: null,
                        statusLabel: word.status.label,
                        statusColor: statusColor,
                        hint: 'Tarjimani ko‘rish uchun bosing ↻',
                        onSpeak: () => SpeechService.instance.speak(
                          frontText,
                          languageCode: frontLangIso,
                          utteranceId: 'fc_front_${word.id}',
                        ),
                      ),
              );
            },
          ),
        );

        final content = Column(
          mainAxisSize: isCompactHeight ? MainAxisSize.min : MainAxisSize.max,
          children: [
            // Controls & Counter Row
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_index + 1} / ${_deckOrder.length}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (deckName.isNotEmpty)
                  Expanded(
                    child: Text(
                      deckName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                ActionChip(
                  avatar: const Icon(Icons.swap_horiz_rounded, size: 15),
                  visualDensity: VisualDensity.compact,
                  labelPadding: EdgeInsets.zero,
                  label: Text(
                    '$frontCode → $backCode',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: () {
                    setState(() {
                      _swappedDirection = !_swappedDirection;
                      _setFlipped(false);
                    });
                  },
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: _shuffled ? 'Tartibli' : 'Aralashtirish',
                  onPressed: () {
                    setState(() {
                      _shuffled = !_shuffled;
                      _syncDeckOrder(resetIndex: true);
                    });
                  },
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.shuffle_rounded,
                    size: 20,
                    color: _shuffled
                        ? AppTheme.primary
                        : AppTheme.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  tooltip: 'So‘zni tahrirlash',
                  onPressed: () => widget.onEditWord(word),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 19,
                    color: AppTheme.primary,
                  ),
                ),
                IconButton(
                  tooltip: 'So‘zni o‘chirish',
                  onPressed: () => widget.onDeleteWord(word),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: Colors.red.shade600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (_index + 1) / _deckOrder.length,
                minHeight: 4,
                backgroundColor: AppTheme.surfaceContainer,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            if (isCompactHeight)
              SizedBox(height: 190, child: cardWidget)
            else
              Expanded(child: cardWidget),
            const SizedBox(height: 12),
            // Prev / Flip / Next row
            Row(
              children: [
                IconButton.outlined(
                  tooltip: 'Oldingi',
                  onPressed: _index > 0 ? () => _goTo(_index - 1) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _toggleFlip,
                    icon: const Icon(Icons.flip_rounded, size: 18),
                    label: Text(
                      _isFlipped ? 'Asl so‘zni ko‘rish' : 'Tarjimasini ko‘rish',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Keyingi',
                  onPressed: _index < _deckOrder.length - 1
                      ? () => _goTo(_index + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Quick mastery mark row
            Row(
              children: [
                Expanded(
                  child: _FlashcardStatusBtn(
                    label: 'Qiyin',
                    color: AppTheme.hardWordColor,
                    selected: word.status == WordStatus.hard,
                    onTap: () => _markAndNext(word, WordStatus.hard),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FlashcardStatusBtn(
                    label: 'Yangi',
                    color: AppTheme.newWordColor,
                    selected: word.status == WordStatus.newWord,
                    onTap: () => _markAndNext(word, WordStatus.newWord),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FlashcardStatusBtn(
                    label: 'Yodlangan',
                    color: AppTheme.masteredWordColor,
                    selected: word.status == WordStatus.mastered,
                    onTap: () => _markAndNext(word, WordStatus.mastered),
                  ),
                ),
              ],
            ),
          ],
        );

        if (isCompactHeight) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: content,
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: content,
        );
      },
    );
  }
}

class _FlashcardFace extends StatelessWidget {
  const _FlashcardFace({
    required this.isBack,
    required this.langBadge,
    required this.speechLanguageCode,
    required this.category,
    required this.mainText,
    required this.secondaryText,
    required this.statusLabel,
    required this.statusColor,
    required this.hint,
    required this.onSpeak,
  });

  final bool isBack;
  final String langBadge;
  final String speechLanguageCode;
  final String category;
  final String mainText;
  final String? secondaryText;
  final String statusLabel;
  final Color statusColor;
  final String hint;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: isBack ? AppTheme.primarySoft : AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isBack
              ? AppTheme.primary.withValues(alpha: 0.35)
              : AppTheme.outlineVariant,
          width: isBack ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1D2428).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isBack
                      ? AppTheme.primary
                      : AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  langBadge,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: isBack ? Colors.white : AppTheme.primary,
                  ),
                ),
              ),
              if (category.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    category,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              FutureBuilder<bool>(
                future: SpeechService.instance.canSpeak(speechLanguageCode),
                builder: (context, availability) {
                  if (availability.data != true) return const SizedBox.shrink();
                  return IconButton(
                    tooltip: 'Talaffuz',
                    onPressed: onSpeak,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      backgroundColor: isBack
                          ? AppTheme.surfaceContainerLowest
                          : AppTheme.primarySoft,
                    ),
                    icon: const Icon(
                      Icons.volume_up_rounded,
                      color: AppTheme.primary,
                      size: 19,
                    ),
                  );
                },
              ),
            ],
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (secondaryText != null) ...[
                      Text(
                        secondaryText!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Text(
                      mainText,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: mainText.length > 26 ? 20 : 25,
                        fontWeight: FontWeight.w800,
                        color: isBack
                            ? AppTheme.onPrimarySoft
                            : AppTheme.onSurface,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Text(
            hint,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: AppTheme.onSurfaceVariant.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlashcardStatusBtn extends StatelessWidget {
  const _FlashcardStatusBtn({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        backgroundColor: selected ? color : color.withValues(alpha: 0.08),
        foregroundColor: selected ? Colors.white : color,
        side: BorderSide(
          color: selected ? color : color.withValues(alpha: 0.35),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _EmptyVocabState extends StatelessWidget {
  const _EmptyVocabState({
    required this.pair,
    required this.hasAnyInDeck,
    required this.onAddWord,
    required this.onImportText,
    required this.onResetFilters,
  });

  final LanguagePair pair;
  final bool hasAnyInDeck;
  final VoidCallback onAddWord;
  final VoidCallback onImportText;
  final VoidCallback onResetFilters;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasAnyInDeck ? Icons.filter_alt_off_rounded : Icons.book_outlined,
              size: 48,
              color: AppTheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              hasAnyInDeck
                  ? 'Tanlangan filtr bo‘yicha so‘z topilmadi'
                  : '${pair.displayLabel} juftligida hozircha so‘z yo‘q',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasAnyInDeck ? 'Qidiruv yoki holat filtrini tozalab ko‘ring.' : 'Yangi so‘zlarni qo‘lda qo‘shing yoki xom matndan AI yordamida kartochkalar yarating.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.onSurfaceVariant,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (hasAnyInDeck)
                  OutlinedButton(
                    onPressed: onResetFilters,
                    child: const Text('Filtrlarni tozalash'),
                  ),
                FilledButton.icon(
                  onPressed: onAddWord,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('So‘z qo‘shish'),
                ),
                FilledButton.tonalIcon(
                  onPressed: onImportText,
                  icon: const Icon(Icons.auto_fix_high_rounded),
                  label: const Text('AI Matndan import'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WordFormSheet extends StatefulWidget {
  const _WordFormSheet({
    required this.controller,
    required this.initialDeckId,
    this.existing,
  });

  final AppController controller;
  final int initialDeckId;
  final WordEntry? existing;

  @override
  State<_WordFormSheet> createState() => _WordFormSheetState();
}

class _WordFormSheetState extends State<_WordFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _sourceCtrl;
  late final TextEditingController _targetCtrl;
  late final TextEditingController _noteCtrl;
  late int _deckId;
  late WordStatus _status;
  bool _saving = false;
  String? _formError;
  int _addedCount = 0;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final pair = widget.controller.selectedPair;
    if (existing != null) {
      final aligned = existing.alignedForPair(pair);
      _sourceCtrl = TextEditingController(text: aligned.prompt);
      _targetCtrl = TextEditingController(text: aligned.answer);
      _noteCtrl = TextEditingController(text: existing.extraNote);
      _deckId = existing.deckId;
      _status = existing.status;
    } else {
      _sourceCtrl = TextEditingController();
      _targetCtrl = TextEditingController();
      _noteCtrl = TextEditingController();
      _deckId = widget.initialDeckId;
      _status = WordStatus.newWord;
    }
  }

  @override
  void dispose() {
    _sourceCtrl.dispose();
    _targetCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool keepOpen}) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _formError = null;
    });
    final pair = widget.controller.selectedPair;

    try {
      final existing = widget.existing;
      if (existing != null) {
        await widget.controller.updateWord(
          existing.copyWith(
            deckId: _deckId,
            sourceLang: pair.sourceCode,
            targetLang: pair.targetCode,
            wordSource: _sourceCtrl.text.trim(),
            wordTarget: _targetCtrl.text.trim(),
            extraNote: _noteCtrl.text.trim(),
            status: _status,
          ),
        );
        if (mounted) Navigator.pop(context);
      } else {
        await widget.controller.addWord(
          deckId: _deckId,
          pair: pair,
          wordSource: _sourceCtrl.text.trim(),
          wordTarget: _targetCtrl.text.trim(),
          extraNote: _noteCtrl.text.trim(),
          status: _status,
        );
        if (!mounted) return;
        if (keepOpen) {
          _sourceCtrl.clear();
          _targetCtrl.clear();
          setState(() => _addedCount++);
        } else {
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _formError = 'Saqlashda xatolik: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final pair = ctrl.selectedPair;
    final isEdit = widget.existing != null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEdit ? 'So‘zni tahrirlash' : 'Yangi so‘z qo‘shish',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (_addedCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.masteredWordColor.withValues(
                          alpha: 0.12,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '+$_addedCount saqlandi',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.masteredWordColor,
                        ),
                      ),
                    ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: ctrl.decks.any((d) => d.id == _deckId)
                    ? _deckId
                    : ctrl.decks.first.id,
                decoration: const InputDecoration(
                  labelText: 'To‘plam',
                  isDense: true,
                ),
                items: ctrl.decks
                    .map(
                      (d) => DropdownMenuItem<int>(
                        value: d.id,
                        child: Text(d.title, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _deckId = v);
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _sourceCtrl,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: '${pair.sourceDisplayName} (${pair.sourceShort})',
                  isDense: true,
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'So‘zni kiriting' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _targetCtrl,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: '${pair.targetDisplayName} (${pair.targetShort})',
                  isDense: true,
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Tarjimasini kiriting'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Kategoriya / izoh (ixtiyoriy)',
                  hintText: 'Masalan: Ot, Fe’l, Sifat, Ibora',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: ['Ot', 'Fe’l', 'Sifat', 'Ibora']
                    .map(
                      (tag) => ActionChip(
                        label: Text(tag),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _noteCtrl.text = tag,
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              SegmentedButton<WordStatus>(
                segments: WordStatus.values
                    .map(
                      (s) => ButtonSegment<WordStatus>(
                        value: s,
                        label: Text(s.label),
                      ),
                    )
                    .toList(),
                selected: {_status},
                onSelectionChanged: (set) {
                  setState(() => _status = set.first);
                },
              ),
              const SizedBox(height: 12),
              if (_formError != null) ...[
                Text(
                  _formError!,
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  if (!isEdit) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving
                            ? null
                            : () => _submit(keepOpen: true),
                        child: const Text('Saqlash + yana'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving
                          ? null
                          : () => _submit(keepOpen: false),
                      child: Text(isEdit ? 'Yangilash' : 'Saqlash'),
                    ),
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
