import 'package:material_ui/material_ui.dart';

import '../models/generated_text.dart';
import '../models/language_pair.dart';
import '../models/word_entry.dart';
import '../services/gemini_service.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/highlighted_text_view.dart';

/// "Matn" tab: generate stories/dialogues/practical texts from selected words with 30-day expiry.
class TextsTab extends StatefulWidget {
  const TextsTab({
    super.key,
    required this.controller,
    required this.onOpenSettings,
  });

  final AppController controller;
  final VoidCallback onOpenSettings;

  @override
  State<TextsTab> createState() => _TextsTabState();
}

class _TextsTabState extends State<TextsTab> {
  GeneratedTextType _textType = GeneratedTextType.shortStory;
  String? _studyLangCodeOverride;
  final Set<int> _selectedWordIds = {};
  bool _isGenerating = false;
  String? _error;

  String _resolvedStudyLanguage(LanguagePair pair) {
    final override = _studyLangCodeOverride;
    if (override == pair.sourceCode || override == pair.targetCode) {
      return override!;
    }
    return pair.sourceCode;
  }

  List<WordEntry> _resolveSelectedWords(List<WordEntry> pool) {
    final chosen = pool
        .where((w) => w.id != null && _selectedWordIds.contains(w.id))
        .toList();
    if (chosen.isNotEmpty) return chosen;

    // Default to up to 8 prioritized words (hard -> new -> mastered).
    int priorityRank(WordStatus s) {
      switch (s) {
        case WordStatus.hard:
          return 0;
        case WordStatus.newWord:
          return 1;
        case WordStatus.mastered:
          return 2;
      }
    }

    final sorted = [
      ...pool,
    ]..sort((a, b) => priorityRank(a.status).compareTo(priorityRank(b.status)));
    return sorted.take(8).toList();
  }

  Future<void> _openWordPicker(List<WordEntry> pool) async {
    final pair = widget.controller.selectedPair;
    final tempSelected = Set<int>.from(
      _selectedWordIds.isEmpty
          ? _resolveSelectedWords(pool).map((w) => w.id).whereType<int>()
          : _selectedWordIds,
    );

    final result = await showModalBottomSheet<Set<int>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            maxChildSize: 0.94,
            minChildSize: 0.45,
            builder: (_, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'So‘zlarni tanlang (${tempSelected.length})',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setSheetState(() => tempSelected.clear());
                        },
                        child: const Text('Tozalash'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, tempSelected),
                        child: const Text('Tayyor'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: pool.length,
                    itemBuilder: (_, i) {
                      final w = pool[i];
                      final id = w.id;
                      if (id == null) return const SizedBox.shrink();
                      final aligned = w.alignedForPair(pair);
                      return CheckboxListTile(
                        value: tempSelected.contains(id),
                        onChanged: (checked) {
                          setSheetState(() {
                            if (checked == true) {
                              tempSelected.add(id);
                            } else {
                              tempSelected.remove(id);
                            }
                          });
                        },
                        title: Text(
                          '${aligned.prompt} ↔ ${aligned.answer}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: w.extraNote.isNotEmpty
                            ? Text('${w.extraNote} • ${w.status.label}')
                            : Text(w.status.label),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _selectedWordIds
          ..clear()
          ..addAll(result);
      });
    }
  }

  Future<void> _generateText() async {
    final ctrl = widget.controller;
    final pair = ctrl.selectedPair;
    final pool = ctrl.activePairWords;
    if (pool.isEmpty) {
      setState(() {
        _error =
            '${pair.displayLabel} juftligida matn tuzish uchun so‘zlar yo‘q.';
      });
      return;
    }

    final wordsToUse = _resolveSelectedWords(pool);
    setState(() {
      _isGenerating = true;
      _error = null;
    });

    try {
      final saved = await ctrl.generateAndSaveStudyText(
        selectedWords: wordsToUse,
        pair: pair,
        textType: _textType,
        studyLanguageCode: _resolvedStudyLanguage(pair),
      );
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => GeneratedTextDetailScreen(
            entry: saved,
            onDelete: () async {
              if (saved.id != null) await ctrl.deleteGeneratedText(saved.id!);
            },
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Matn yaratishda xatolik: $e');
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final pair = ctrl.selectedPair;
    final pool = ctrl.activePairWords;
    final activeWords = _resolveSelectedWords(pool);
    final studyLang = _resolvedStudyLanguage(pair);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!ctrl.hasApiKey)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.key_off_rounded,
                    color: AppTheme.hardWordColor,
                    size: 19,
                  ),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text(
                      'Gemini kaliti kerak',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onOpenSettings,
                    child: const Text('Sozlamalar'),
                  ),
                ],
              ),
            ),
          ),

        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Yangi matn yaratish',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Lug‘at so‘zlaringiz asosida',
                            style: TextStyle(
                              color: AppTheme.onSurfaceVariant,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Tooltip(
                      message: 'Yaratilgan matnlar 30 kundan keyin o‘chiriladi. Lug‘at so‘zlari saqlanadi.',
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(
                          Icons.info_outline_rounded,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  pair.displayLabel,
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<GeneratedTextType>(
                  initialValue: _textType,
                  decoration: const InputDecoration(
                    labelText: 'Matn turi',
                    prefixIcon: Icon(Icons.auto_stories_rounded, size: 20),
                    isDense: true,
                  ),
                  items: GeneratedTextType.values
                      .map(
                        (type) => DropdownMenuItem(
                          value: type,
                          child: Text(type.label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _textType = value);
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${activeWords.length} ta so‘z kiritiladi',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: pool.isEmpty
                          ? null
                          : () => _openWordPicker(pool),
                      icon: const Icon(Icons.checklist_rounded, size: 18),
                      label: const Text('O‘zgartirish'),
                    ),
                  ],
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  title: const Text(
                    'Qo‘shimcha sozlamalar',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    'Matn tili: ${studyLang == pair.sourceCode ? pair.sourceDisplayName : pair.targetDisplayName}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  children: [
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: pair.sourceCode,
                          label: Text(pair.sourceDisplayName),
                        ),
                        ButtonSegment(
                          value: pair.targetCode,
                          label: Text(pair.targetDisplayName),
                        ),
                      ],
                      selected: {studyLang},
                      onSelectionChanged: (selection) {
                        setState(
                          () => _studyLangCodeOverride = selection.first,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _isGenerating || pool.isEmpty
                        ? null
                        : _generateText,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    icon: _isGenerating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.auto_stories_rounded),
                    label: Text(
                      _isGenerating
                          ? 'Matn yaratilmoqda...'
                          : 'AI bilan matn yaratish',
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Colors.red.shade700,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Saqlangan matnlar',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              '${ctrl.generatedTexts.length} ta',
              style: const TextStyle(color: Color(0xFF64748B)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (ctrl.generatedTexts.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: const [
                  Icon(
                    Icons.article_outlined,
                    size: 40,
                    color: Color(0xFF94A3B8),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Hozircha saqlangan matn yo‘q',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Yuqoridan so‘zlarni tanlab hikoya, dialog yoki amaliy matn yarating.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                  ),
                ],
              ),
            ),
          )
        else
          ...ctrl.generatedTexts.map((entry) {
            final remaining = entry.daysRemaining();
            final urgent = remaining <= 5;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => GeneratedTextDetailScreen(
                          entry: entry,
                          onDelete: () async {
                            if (entry.id != null) {
                              await ctrl.deleteGeneratedText(entry.id!);
                            }
                          },
                        ),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                entry.pair.displayLabel,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    (urgent
                                            ? AppTheme.hardWordColor
                                            : AppTheme.secondary)
                                        .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 12,
                                    color: urgent
                                        ? AppTheme.hardWordColor
                                        : AppTheme.secondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    entry.expiryBadgeText(),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: urgent
                                          ? AppTheme.hardWordColor
                                          : AppTheme.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                              ),
                              onPressed: () {
                                if (entry.id != null) {
                                  ctrl.deleteGeneratedText(entry.id!);
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          entry.title,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          entry.content,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Ajratilgan so‘zlar: ${entry.usedWords.length} ta',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Reader screen highlighting all used vocabulary words inside a saved generated text.
class GeneratedTextDetailScreen extends StatelessWidget {
  const GeneratedTextDetailScreen({
    super.key,
    required this.entry,
    required this.onDelete,
  });

  final GeneratedTextEntry entry;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final used = entry.usedWords;
    final parts = entry.content.split('\n\n---\nTarjima:\n');
    final mainBody = parts.first;
    final translation = parts.length > 1 ? parts.sublist(1).join('\n') : '';

    return Scaffold(
      appBar: AppBar(
        title: Text(entry.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'O‘chirish',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              await onDelete();
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDFA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF99F6E4)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.timer_outlined,
                  size: 18,
                  color: AppTheme.secondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${entry.pair.displayLabel} • ${entry.expiryBadgeText()}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF115E59),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Sariq rangdagi so‘zlar lug‘atingizdan olingan (ustiga bosing):',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  HighlightedTextView(
                    text: mainBody,
                    usedWords: used,
                    onWordTapped: (ref) {
                      final note = ref.translation.isNotEmpty
                          ? '${ref.word} — ${ref.translation}'
                          : ref.word;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(note)));
                    },
                  ),
                ],
              ),
            ),
          ),
          if (translation.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: ExpansionTile(
                title: const Text(
                  'Tarjima',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText(
                      translation,
                      style: const TextStyle(
                        fontSize: 14.5,
                        height: 1.55,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (used.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Matnda ishlatilgan so‘zlar',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: used
                  .map(
                    (ref) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF9C3),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFDE047)),
                      ),
                      child: Text(
                        ref.translation.isNotEmpty
                            ? '${ref.word} — ${ref.translation}'
                            : ref.word,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF713F12),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
