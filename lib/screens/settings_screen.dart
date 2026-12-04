import 'package:material_ui/material_ui.dart';

import '../services/gemini_service.dart';
import '../services/secure_key_service.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';

/// Settings screen — Memory design.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _keyController;
  bool _obscureKey = true;
  bool _isSaving = false;
  bool _isTesting = false;
  String? _statusMessage;
  bool _statusIsSuccess = false;

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController(
      text: widget.controller.hasCustomApiKey
          ? (widget.controller.apiKey ?? '')
          : '',
    );
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    final text = normalizeApiKey(_keyController.text);
    if (text.isEmpty) {
      setState(() {
        _statusMessage = 'Saqlash uchun Gemini API kalitini kiriting.';
        _statusIsSuccess = false;
      });
      return;
    }
    _keyController.text = text;
    setState(() {
      _isSaving = true;
      _statusMessage = null;
    });
    try {
      await widget.controller.saveApiKey(text);
      if (!mounted) return;
      setState(() {
        _statusMessage = 'API kalit qurilma xavfsiz xotirasiga saqlandi.';
        _statusIsSuccess = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Saqlashda xatolik: $e';
        _statusIsSuccess = false;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _testKey() async {
    final candidate = normalizeApiKey(_keyController.text);
    final testingCustom = candidate.isNotEmpty;
    if (testingCustom) {
      _keyController.text = candidate;
    }
    if (!testingCustom && !widget.controller.hasApiKey) {
      setState(() {
        _statusMessage = 'Tekshirish uchun avval Gemini API kalitini kiriting.';
        _statusIsSuccess = false;
      });
      return;
    }
    setState(() {
      _isTesting = true;
      _statusMessage = null;
    });
    try {
      final reply = await widget.controller.testApiKey(
        testingCustom ? candidate : null,
      );
      if (testingCustom) {
        await widget.controller.saveApiKey(candidate);
      }
      if (!mounted) return;
      final model = widget.controller.activeGeminiModel;
      setState(() {
        _statusMessage = testingCustom
            ? 'Ulanish muvaffaqiyatli! $model javob berdi ($reply) va kalit saqlandi.'
            : 'Standart Gemini API ulangan! $model javob berdi ($reply).';
        _statusIsSuccess = true;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.message;
        _statusIsSuccess = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Tekshirishda xatolik: $e';
        _statusIsSuccess = false;
      });
    } finally {
      if (mounted) setState(() => _isTesting = false);
    }
  }

  Future<void> _deleteKey() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('API kalitni o‘chirish'),
        content: Text(
          widget.controller.hasBuiltInApiKey
              ? 'Shaxsiy Gemini API kaliti xavfsiz xotiradan o‘chiriladi va ilova standart API kalitiga qaytadi. Davom etasizmi?'
              : 'Saqlangan Gemini API kaliti xavfsiz xotiradan o‘chiriladi. Davom etasizmi?',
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
    if (confirmed != true) return;

    await widget.controller.deleteApiKey();
    _keyController.clear();
    if (!mounted) return;
    setState(() {
      _statusMessage = widget.controller.hasBuiltInApiKey
          ? 'Shaxsiy kalit o‘chirildi. Ilova standart API kalitiga qaytdi.'
          : 'Saqlangan API kalit o‘chirildi.';
      _statusIsSuccess = true;
    });
  }

  Future<void> _runManualCleanup() async {
    final removed = await widget.controller.cleanupExpiredTexts();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          removed > 0
              ? '30 kundan oshgan $removed ta matn o‘chirildi.'
              : 'Muddati o‘tgan matnlar topilmadi.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppTheme.surfaceContainerLowest,
            title: const Text(
              'Sozlamalar',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 18,
                color: AppTheme.onSurface,
              ),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            children: [
              if (ctrl.hasBuiltInApiKey) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.secondarySoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.secondaryContainer),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: AppTheme.secondary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Gemini AI faol — Memory standart API kaliti orqali ishlaydi. '
                          'Ixtiyoriy: o\'z shaxsiy kalitingizni quyida kiriting.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.onSecondaryContainer,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.vpn_key_rounded,
                            color: ctrl.hasApiKey
                                ? AppTheme.masteredWordColor
                                : AppTheme.hardWordColor,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Gemini API kaliti',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (ctrl.hasApiKey
                                          ? AppTheme.masteredWordColor
                                          : AppTheme.hardWordColor)
                                      .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              ctrl.hasCustomApiKey
                                  ? 'Saqlangan'
                                  : (ctrl.hasBuiltInApiKey
                                        ? 'Standart AI faol'
                                        : 'Kiritilmagan'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: ctrl.hasApiKey
                                    ? AppTheme.masteredWordColor
                                    : AppTheme.hardWordColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Kalit Android qurilmasidagi xavfsiz xotirada (flutter_secure_storage) saqlanadi va AI suhbat, ovozli suhbat, matn yaratish hamda so‘z importi uchun ishlatiladi.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF475569),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _keyController,
                        obscureText: _obscureKey,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: 'Gemini API Key',
                          hintText: ctrl.hasBuiltInApiKey
                              ? 'Ixtiyoriy shaxsiy kalit (AIza...)'
                              : 'AIza... (Google AI Studio kaliti)',
                          suffixIcon: IconButton(
                            tooltip: _obscureKey ? 'Ko‘rsatish' : 'Yashirish',
                            icon: Icon(
                              _obscureKey
                                  ? Icons.visibility_rounded
                                  : Icons.visibility_off_rounded,
                            ),
                            onPressed: () {
                              setState(() => _obscureKey = !_obscureKey);
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: _isSaving || _isTesting
                                ? null
                                : _saveKey,
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_rounded, size: 18),
                            label: const Text('Saqlash'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _isSaving || _isTesting
                                ? null
                                : _testKey,
                            icon: _isTesting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.wifi_tethering_rounded,
                                    size: 18,
                                  ),
                            label: const Text('Kalitni tekshirish'),
                          ),
                          if (ctrl.hasCustomApiKey)
                            TextButton.icon(
                              onPressed: _isSaving || _isTesting
                                  ? null
                                  : _deleteKey,
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: Colors.red.shade600,
                              ),
                              label: Text(
                                'O‘chirish',
                                style: TextStyle(color: Colors.red.shade600),
                              ),
                            ),
                        ],
                      ),
                      if (_statusMessage != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color:
                                (_statusIsSuccess
                                        ? AppTheme.masteredWordColor
                                        : Colors.red.shade600)
                                    .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color:
                                  (_statusIsSuccess
                                          ? AppTheme.masteredWordColor
                                          : Colors.red.shade600)
                                      .withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            _statusMessage!,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: _statusIsSuccess
                                  ? const Color(0xFF065F46)
                                  : Colors.red.shade800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.storage_rounded, color: AppTheme.primary),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Mahalliy xotira (SQLite)',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _StatRow(
                        label: 'To‘plamlar (decks)',
                        value: '${ctrl.decks.length} ta',
                      ),
                      const Divider(height: 18),
                      _StatRow(
                        label: 'Saqlangan so‘zlar (hech qachon o‘chirilmaydi)',
                        value: '${ctrl.allWords.length} ta',
                      ),
                      const Divider(height: 18),
                      _StatRow(
                        label: 'Yaratilgan matnlar (30 kunlik saqlash)',
                        value: '${ctrl.generatedTexts.length} ta',
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _runManualCleanup,
                        icon: const Icon(
                          Icons.cleaning_services_rounded,
                          size: 18,
                        ),
                        label: const Text(
                          'Muddati o‘tgan matnlarni tekshirish',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFF334155), fontSize: 13.5),
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ],
    );
  }
}
