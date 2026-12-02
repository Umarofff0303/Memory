import 'package:material_ui/material_ui.dart';

import '../models/language_pair.dart';
import '../services/gemini_service.dart';
import '../state/app_controller.dart';
import '../widgets/language_pair_selector.dart';

/// Raw Text -> Flashcards screen using Gemini 2.5 Flash structured JSON output.
class ImportFlashcardsScreen extends StatefulWidget {
  const ImportFlashcardsScreen({
    super.key,
    required this.controller,
    required this.onOpenSettings,
    this.initialDeckId,
  });

  final AppController controller;
  final VoidCallback onOpenSettings;
  final int? initialDeckId;

  @override
  State<ImportFlashcardsScreen> createState() => _ImportFlashcardsScreenState();
}

class _DraftCardItem {
  _DraftCardItem({
    required this.sourceController,
    required this.targetController,
    required this.noteController,
  });

  final TextEditingController sourceController;
  final TextEditingController targetController;
  final TextEditingController noteController;
  bool selected = true;

  void dispose() {
    sourceController.dispose();
    targetController.dispose();
    noteController.dispose();
  }
}

class _ImportFlashcardsScreenState extends State<ImportFlashcardsScreen> {
  final TextEditingController _rawTextCtrl = TextEditingController();
  late LanguagePair _targetPair;
  int? _deckId;
  bool _isParsing = false;
  bool _isSaving = false;
  String? _error;
  final List<_DraftCardItem> _drafts = [];

  @override
  void initState() {
    super.initState();
    _targetPair = widget.controller.selectedPair;
    final decks = widget.controller.decks;
    if (widget.initialDeckId != null &&
        decks.any((d) => d.id == widget.initialDeckId)) {
      _deckId = widget.initialDeckId;
    } else if (decks.isNotEmpty) {
      _deckId = decks.first.id;
    }
  }

  @override
  void dispose() {
    _rawTextCtrl.dispose();
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  void _clearDrafts() {
    for (final d in _drafts) {
      d.dispose();
    }
    _drafts.clear();
  }

  Future<void> _createDeckInline() async {
    final textCtrl = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yangi to‘plam'),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'To‘plam nomi'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            onPressed: () {
              final t = textCtrl.text.trim();
              if (t.isNotEmpty) Navigator.pop(ctx, t);
            },
            child: const Text('Yaratish'),
          ),
        ],
      ),
    );
    textCtrl.dispose();

    if (title != null && title.isNotEmpty) {
      final created = await widget.controller.createDeck(title);
      if (mounted) {
        setState(() => _deckId = created.id);
      }
    }
  }

  Future<void> _parseWithGemini() async {
    setState(() {
      _isParsing = true;
      _error = null;
    });
    try {
      final parsed = await widget.controller.parseFlashcardsFromText(
        rawText: _rawTextCtrl.text,
        pair: _targetPair,
      );
      if (!mounted) return;
      setState(() {
        _clearDrafts();
        for (final card in parsed) {
          _drafts.add(
            _DraftCardItem(
              sourceController: TextEditingController(text: card.wordSource),
              targetController: TextEditingController(text: card.wordTarget),
              noteController: TextEditingController(text: card.extraNote),
            ),
          );
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Xatolik: $e');
    } finally {
      if (mounted) setState(() => _isParsing = false);
    }
  }

  void _addEmptyRow() {
    setState(() {
      _drafts.add(
        _DraftCardItem(
          sourceController: TextEditingController(),
          targetController: TextEditingController(),
          noteController: TextEditingController(),
        ),
      );
    });
  }

  Future<void> _saveSelected() async {
    final ctrl = widget.controller;
    int? targetDeckId = _deckId;
    if (targetDeckId == null || !ctrl.decks.any((d) => d.id == targetDeckId)) {
      if (ctrl.decks.isEmpty) {
        final created = await ctrl.createDeck('AI Import');
        targetDeckId = created.id;
      } else {
        targetDeckId = ctrl.decks.first.id;
      }
    }
    if (targetDeckId == null || !mounted) return;

    final toSave = <ParsedFlashcard>[];
    for (final d in _drafts) {
      if (!d.selected) continue;
      final s = d.sourceController.text.trim();
      final t = d.targetController.text.trim();
      final n = d.noteController.text.trim();
      if (s.isNotEmpty && t.isNotEmpty) {
        toSave.add(
          ParsedFlashcard(wordSource: s, wordTarget: t, extraNote: n),
        );
      }
    }

    if (toSave.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Saqlash uchun kamida bitta to‘liq kartochka tanlang.'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      ctrl.setSelectedPair(_targetPair);
      final inserted = await ctrl.addParsedFlashcards(
        deckId: targetDeckId,
        pair: _targetPair,
        cards: toSave,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${inserted.length} ta so‘z lug‘atga saqlandi.'),
        ),
      );
      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final selectedCount = _drafts.where((d) => d.selected).length;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Matndan kartochkalar'),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!ctrl.hasApiKey)
                Card(
                  color: const Color(0xFFFFFBEB),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.key_off_rounded,
                          color: Color(0xFFD97706),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'AI bilan matn ajratish uchun avval Gemini API kalitini kiriting.',
                            style: TextStyle(fontSize: 13),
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
              if (!ctrl.hasApiKey) const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '1. Til juftligi va to‘plam',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          LanguagePairSelector(
                            selectedPair: _targetPair,
                            onChanged: (p) => setState(() => _targetPair = p),
                          ),
                          TextButton.icon(
                            onPressed: _createDeckInline,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Yangi to‘plam'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (ctrl.decks.isNotEmpty)
                        DropdownButtonFormField<int>(
                          isExpanded: true,
                          initialValue:
                              ctrl.decks.any((d) => d.id == _deckId)
                                  ? _deckId
                                  : ctrl.decks.first.id,
                          decoration: const InputDecoration(
                            labelText: 'Saqlanadigan to‘plam',
                          ),
                          items: ctrl.decks
                              .map(
                                (d) => DropdownMenuItem<int>(
                                  value: d.id,
                                  child: Text(
                                    d.title,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _deckId = v),
                        ),
                      const SizedBox(height: 14),
                      const Text(
                        '2. Xom matnni joylashtiring',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Istalgan matn, konspekt, maqola yoki so‘zlar ro‘yxatini kiriting. Gemini avtomatik ravishda kartochkalar yaratadi.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _rawTextCtrl,
                        minLines: 4,
                        maxLines: 8,
                        decoration: const InputDecoration(
                          hintText:
                              'Masalan: pedestrian crossing - piyodalar o‘tish joyi, intersection, traffic jam...',
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _isParsing ? null : _parseWithGemini,
                          icon: _isParsing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.auto_awesome_rounded),
                          label: Text(
                            _isParsing
                                ? 'AI tahlil qilmoqda...'
                                : 'AI bilan kartochkalar ajratish',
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
              if (_drafts.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '3. Tekshirish va tahrirlash (${_drafts.length} ta)',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        final allSelected = selectedCount == _drafts.length;
                        setState(() {
                          for (final d in _drafts) {
                            d.selected = !allSelected;
                          }
                        });
                      },
                      child: Text(
                        selectedCount == _drafts.length
                            ? 'Bekor qilish'
                            : 'Hammasini tanlash',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...List.generate(_drafts.length, (i) {
                  final item = _drafts[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Checkbox(
                                  value: item.selected,
                                  onChanged: (v) {
                                    setState(() => item.selected = v ?? false);
                                  },
                                ),
                                Text(
                                  '#${i + 1}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 20,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _drafts[i].dispose();
                                      _drafts.removeAt(i);
                                    });
                                  },
                                ),
                              ],
                            ),
                            TextField(
                              controller: item.sourceController,
                              decoration: InputDecoration(
                                labelText: _targetPair.sourceDisplayName,
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: item.targetController,
                              decoration: InputDecoration(
                                labelText: _targetPair.targetDisplayName,
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: item.noteController,
                              decoration: const InputDecoration(
                                labelText: 'Izoh / kategoriya',
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                OutlinedButton.icon(
                  onPressed: _addEmptyRow,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Yana qator qo‘shish'),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed:
                      _isSaving || selectedCount == 0 ? null : _saveSelected,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_alt_rounded),
                  label: Text('Tanlanganlarni saqlash ($selectedCount)'),
                ),
                const SizedBox(height: 24),
              ],
            ],
          ),
        );
      },
    );
  }
}
