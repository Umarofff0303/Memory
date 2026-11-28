import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models/chat_message.dart';
import '../models/word_entry.dart';
import '../services/gemini_service.dart';
import '../services/speech_service.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';

enum _TutorMode { text, audio }

/// "AI Chat" tab: trilingual tutor supporting both Text Chat and live Audio Chat.
class ChatTab extends StatefulWidget {
  const ChatTab({
    super.key,
    required this.controller,
    required this.onOpenSettings,
  });

  final AppController controller;
  final VoidCallback onOpenSettings;

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  _TutorMode _mode = _TutorMode.text;
  bool _onlyHardAndNew = true;
  bool _sending = false;
  String? _error;

  // Audio recording state (recorder created lazily so widget tests stay clean)
  AudioRecorder? _recorder;
  StreamSubscription<Amplitude>? _ampSub;
  Timer? _recordTimer;
  bool _isRecording = false;
  int _recordSeconds = 0;
  double _voiceLevel = 0.0; // normalized 0..1
  late String _voiceReplyLang; // 'ru' | 'en' | 'uz'

  @override
  void initState() {
    super.initState();
    _voiceReplyLang = widget.controller.selectedPair.sourceCode;
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _ampSub?.cancel();
    _disposeRecorder();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _disposeRecorder() async {
    final rec = _recorder;
    _recorder = null;
    if (rec != null) {
      try {
        await rec.dispose();
      } catch (_) {}
    }
  }

  AudioRecorder _ensureRecorder() {
    return _recorder ??= AudioRecorder();
  }

  List<WordEntry> _contextWords() {
    final pairWords = widget.controller.activePairWords;
    if (!_onlyHardAndNew) return pairWords;
    final priority = pairWords
        .where(
          (w) => w.status == WordStatus.hard || w.status == WordStatus.newWord,
        )
        .toList();
    return priority.isNotEmpty ? priority : pairWords;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _textForLang(ChatMessage msg, String langCode) {
    switch (langCode) {
      case 'ru':
        return msg.russianText;
      case 'en':
        return msg.englishText;
      case 'uz':
        return msg.uzbekText;
      default:
        return msg.russianText;
    }
  }

  Future<void> _send([String? presetText]) async {
    final text = (presetText ?? _inputCtrl.text).trim();
    if (text.isEmpty || _sending || _isRecording) return;

    if (presetText == null) {
      _inputCtrl.clear();
    }
    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      await widget.controller.sendChatMessage(
        text: text,
        vocabularyContext: _contextWords(),
      );
      if (!mounted) return;
      _scrollToBottom();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Xatolik: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _startRecording() async {
    if (_sending || _isRecording) return;
    setState(() => _error = null);
    await SpeechService.instance.stop();

    try {
      final rec = _ensureRecorder();
      final permitted = await rec.hasPermission();
      if (!permitted) {
        if (mounted) {
          setState(() {
            _error =
                'Audio chat uchun mikrofon ruxsati berilmadi. Sozlamalardan ruxsat bering.';
          });
        }
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final filePath = p.join(
        tempDir.path,
        'memory_voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );

      await rec.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 16000,
          numChannels: 1,
          autoGain: true,
          echoCancel: true,
          noiseSuppress: true,
        ),
        path: filePath,
      );

      _recordTimer?.cancel();
      _ampSub?.cancel();
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
        _voiceLevel = 0.2;
      });

      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isRecording) return;
        setState(() => _recordSeconds++);
        if (_recordSeconds >= 60) {
          _stopAndSendRecording();
        }
      });

      _ampSub = rec
          .onAmplitudeChanged(const Duration(milliseconds: 120))
          .listen((amp) {
        if (!mounted || !_isRecording) return;
        // Map dBFS (-50..0) into smooth 0.0..1.0 ring amplitude
        final normalized = ((amp.current + 50.0) / 50.0).clamp(0.0, 1.0);
        setState(() => _voiceLevel = normalized);
      });
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _error = 'Mikrofon ushbu muhitda qo‘llab-quvvatlanmaydi.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Mikrofonni ishga tushirishda xatolik: $e');
      }
    }
  }

  Future<void> _cancelRecording() async {
    _recordTimer?.cancel();
    _ampSub?.cancel();
    setState(() {
      _isRecording = false;
      _recordSeconds = 0;
      _voiceLevel = 0;
    });
    try {
      await _recorder?.cancel();
    } catch (_) {}
  }

  Future<void> _stopAndSendRecording() async {
    if (!_isRecording) return;
    _recordTimer?.cancel();
    _ampSub?.cancel();

    String? recordedPath;
    try {
      recordedPath = await _recorder?.stop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isRecording = false;
          _error = 'Ovozni saqlashda xatolik: $e';
        });
      }
      return;
    }

    if (!mounted) return;
    setState(() {
      _isRecording = false;
      _recordSeconds = 0;
      _voiceLevel = 0;
    });

    if (recordedPath == null || recordedPath.isEmpty) {
      setState(() => _error = 'Ovoz yozib olinmadi.');
      return;
    }

    final file = File(recordedPath);
    if (!await file.exists()) {
      setState(() => _error = 'Ovoz fayli topilmadi.');
      return;
    }
    final bytes = await file.readAsBytes();
    try {
      await file.delete();
    } catch (_) {}

    if (bytes.length < 400) {
      if (mounted) {
        setState(() => _error = 'Ovoz juda qisqa. Biroz uzoqroq gapiring.');
      }
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final aiMsg = await widget.controller.sendAudioChatMessage(
        audioBytes: bytes,
        mimeType: 'audio/mp4',
        vocabularyContext: _contextWords(),
      );
      if (!mounted) return;
      _scrollToBottom();
      // Auto-speak AI reply in active voice mode language
      final spoken = _textForLang(aiMsg, _voiceReplyLang);
      await SpeechService.instance.speak(
        spoken,
        languageCode: _voiceReplyLang,
        utteranceId: 'ai_voice_${aiMsg.timestamp.millisecondsSinceEpoch}',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Audio yuborishda xatolik: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final contextPool = _contextWords();
    final messages = ctrl.chatMessages;

    return Column(
      children: [
        // Top header strip with Matn | Audio toggle
        Container(
          color: AppTheme.surfaceContainerLowest,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              // Matn / Audio segmented toggle (from Stitch Tutor design)
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.outlineVariant),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ModePill(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: 'Matn',
                      selected: _mode == _TutorMode.text,
                      onTap: () => setState(() => _mode = _TutorMode.text),
                    ),
                    _ModePill(
                      icon: Icons.graphic_eq_rounded,
                      label: 'Audio',
                      selected: _mode == _TutorMode.audio,
                      onTap: () => setState(() => _mode = _TutorMode.audio),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${contextPool.length} so‘z',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ),
              FilterChip(
                label: Text(
                  'Qiyin/yangi',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _onlyHardAndNew
                        ? AppTheme.onPrimarySoft
                        : AppTheme.onSurface,
                  ),
                ),
                selected: _onlyHardAndNew,
                selectedColor: AppTheme.primarySoft,
                backgroundColor: AppTheme.surfaceContainerLow,
                checkmarkColor: AppTheme.primary,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                onSelected: (v) => setState(() => _onlyHardAndNew = v),
              ),
              if (messages.isNotEmpty)
                IconButton(
                  tooltip: 'Suhbatni tozalash',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 19),
                  onPressed: () {
                    SpeechService.instance.stop();
                    ctrl.clearChat();
                  },
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (!ctrl.hasApiKey)
          Container(
            color: const Color(0xFFFFFBEB),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.key_off_rounded,
                    size: 18, color: AppTheme.hardWordColor),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'AI Chat uchun Gemini API kalitini kiriting.',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
                TextButton(
                  onPressed: widget.onOpenSettings,
                  child: const Text('Sozlamalar'),
                ),
              ],
            ),
          ),
        Expanded(
          child: _mode == _TutorMode.audio
              ? _buildAudioChatView(messages)
              : _buildTextChatView(messages),
        ),
      ],
    );
  }

  Widget _buildAudioChatView(List<ChatMessage> messages) {
    final lastUser = messages.lastWhere(
      (m) => m.isUser,
      orElse: () => ChatMessage(isUser: true, timestamp: DateTime.now()),
    );
    final lastAi = messages.lastWhere(
      (m) => !m.isUser,
      orElse: () => ChatMessage(isUser: false, timestamp: DateTime.now()),
    );
    final hasConversation =
        lastUser.userText.isNotEmpty || lastAi.uzbekText.isNotEmpty;

    final mm = (_recordSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (_recordSeconds % 60).toString().padLeft(2, '0');

    return Column(
      children: [
        // Audio reply language selector bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'AI ovoz tili:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              for (final entry in const [
                ('ru', 'RU'),
                ('en', 'EN'),
                ('uz', 'UZ'),
              ]) ...[
                ChoiceChip(
                  label: Text(entry.$2, style: const TextStyle(fontSize: 11.5)),
                  selected: _voiceReplyLang == entry.$1,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _voiceReplyLang = entry.$1),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        // Live transcript & AI trilingual response card
        Expanded(
          child: hasConversation
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  children: [
                    if (lastUser.userText.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.outlineVariant),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.mic_rounded,
                                size: 17, color: AppTheme.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Siz: ${lastUser.userText}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (lastAi.uzbekText.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _TrilingualAiBubble(message: lastAi),
                    ],
                  ],
                )
              : Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.record_voice_over_rounded,
                          size: 42,
                          color: AppTheme.primary.withValues(alpha: 0.8),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Jonli Audio Chat',
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Mikrofon tugmasini bosib o‘zbek, rus yoki ingliz tilida gapiring. Memory sizni eshitadi, matnga o‘giradi va ovoz chiqarib uch tilda javob beradi.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        if (_error != null)
          Container(
            width: double.infinity,
            color: const Color(0xFFFEF2F2),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.red.shade700, fontSize: 12.5),
            ),
          ),
        // Speaking status stop button if TTS is actively playing
        ValueListenableBuilder<String?>(
          valueListenable: SpeechService.instance.activeUtteranceId,
          builder: (context, activeId, _) {
            if (activeId == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: OutlinedButton.icon(
                onPressed: SpeechService.instance.stop,
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: const Text('Ovozni to‘xtatish'),
              ),
            );
          },
        ),
        // Stitch-inspired Coral Voice Orb footer
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          decoration: const BoxDecoration(
            color: AppTheme.surfaceContainerLowest,
            border: Border(top: BorderSide(color: AppTheme.outlineVariant)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_isRecording)
                    Padding(
                      padding: const EdgeInsets.only(right: 18),
                      child: IconButton.outlined(
                        tooltip: 'Bekor qilish',
                        onPressed: _cancelRecording,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: EdgeInsets.all(
                      _isRecording ? 8.0 + (_voiceLevel * 12.0) : 0,
                    ),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isRecording
                          ? AppTheme.primary.withValues(alpha: 0.14)
                          : Colors.transparent,
                    ),
                    child: GestureDetector(
                      onTap: _sending
                          ? null
                          : (_isRecording
                              ? _stopAndSendRecording
                              : _startRecording),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _sending
                              ? AppTheme.secondary
                              : (_isRecording
                                  ? AppTheme.primary
                                  : AppTheme.tertiary),
                          boxShadow: [
                            BoxShadow(
                              color: (_isRecording
                                      ? AppTheme.primary
                                      : AppTheme.tertiary)
                                  .withValues(alpha: 0.28),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: _sending
                            ? const Padding(
                                padding: EdgeInsets.all(24),
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                _isRecording
                                    ? Icons.stop_rounded
                                    : Icons.mic_rounded,
                                color: Colors.white,
                                size: 36,
                              ),
                      ),
                    ),
                  ),
                  if (_isRecording) const SizedBox(width: 58),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                _sending
                    ? 'AI ovozingizni tinglab javob yozmoqda...'
                    : (_isRecording
                        ? 'Tinglanmoqda ($mm:$ss) • Yuborish uchun bosing'
                        : 'Gapirish uchun bosing'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _isRecording ? AppTheme.primary : AppTheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTextChatView(List<ChatMessage> messages) {
    return Column(
      children: [
        Expanded(
          child: messages.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const SizedBox(height: 12),
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 44,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Uch tilli AI Tutor',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Har bir AI javobi English, Русский va O‘zbekcha bo‘limlarda ko‘rsatiladi va ovoz bilan tinglash mumkin.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.onSurfaceVariant,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ...[
                      'Lug‘atimdagi qiyin so‘zlardan 3 ta misol gap tuzib ber',
                      'Bugungi so‘zlar bilan qisqa dialog mashq qilaylik',
                      'Menga 3 ta tarjima savoli ber va tekshir',
                    ].map(
                      (starter) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: OutlinedButton.icon(
                          onPressed: _sending ? null : () => _send(starter),
                          icon: const Icon(Icons.chat_bubble_outline_rounded,
                              size: 17),
                          label: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(starter),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.all(12),
                            alignment: Alignment.centerLeft,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(14),
                  itemCount: messages.length + (_sending ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    if (index >= messages.length) {
                      return const Align(
                        alignment: Alignment.centerLeft,
                        child: Card(
                          child: Padding(
                            padding: EdgeInsets.all(14),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                                SizedBox(width: 10),
                                Text('AI uch tilda javob tayyorlamoqda...'),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    final msg = messages[index];
                    return msg.isUser
                        ? _UserChatBubble(
                            text: msg.userText,
                            isAudio: msg.isAudio,
                          )
                        : _TrilingualAiBubble(message: msg);
                  },
                ),
        ),
        if (_error != null)
          Container(
            width: double.infinity,
            color: const Color(0xFFFEF2F2),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              _error!,
              style: TextStyle(color: Colors.red.shade700, fontSize: 12.5),
            ),
          ),
        Container(
          color: AppTheme.surfaceContainerLowest,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          child: Row(
            children: [
              // Quick voice switch / hold-tap mic right next to input
              IconButton(
                tooltip: _isRecording
                    ? 'Yozishni tugatish'
                    : 'Ovozli xabar yuborish',
                onPressed: _sending
                    ? null
                    : (_isRecording ? _stopAndSendRecording : _startRecording),
                style: IconButton.styleFrom(
                  backgroundColor: _isRecording
                      ? AppTheme.tertiary
                      : AppTheme.primarySoft,
                  foregroundColor:
                      _isRecording ? Colors.white : AppTheme.primary,
                ),
                icon: Icon(
                  _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _inputCtrl,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: _isRecording
                        ? 'Tinglanmoqda (${_recordSeconds}s)... to‘xtating'
                        : 'Savol yozing (istalgan tilda)...',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                onPressed: _sending || _isRecording ? null : () => _send(),
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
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
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppTheme.surfaceContainerLowest : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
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
                fontSize: 12,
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

class _UserChatBubble extends StatelessWidget {
  const _UserChatBubble({required this.text, this.isAudio = false});

  final String text;
  final bool isAudio;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: AppTheme.primary,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isAudio) ...[
                const Icon(Icons.mic_rounded, size: 15, color: Colors.white70),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  text,
                  style: const TextStyle(color: Colors.white, fontSize: 14.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrilingualAiBubble extends StatelessWidget {
  const _TrilingualAiBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final msgKey = message.timestamp.microsecondsSinceEpoch.toString();
    return Align(
      alignment: Alignment.centerLeft,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _LangSectionBox(
                badge: 'EN • English',
                text: message.englishText,
                langCode: 'en',
                utteranceId: 'chat_${msgKey}_en',
                bgColor: const Color(0xFFEFF6FF),
                accentColor: const Color(0xFF1D4ED8),
              ),
              const SizedBox(height: 8),
              _LangSectionBox(
                badge: 'RU • Русский',
                text: message.russianText,
                langCode: 'ru',
                utteranceId: 'chat_${msgKey}_ru',
                bgColor: const Color(0xFFF0FDFA),
                accentColor: const Color(0xFF0F766E),
              ),
              const SizedBox(height: 8),
              _LangSectionBox(
                badge: 'UZ • O‘zbekcha',
                text: message.uzbekText,
                langCode: 'uz',
                utteranceId: 'chat_${msgKey}_uz',
                bgColor: const Color(0xFFECFDF5),
                accentColor: const Color(0xFF047857),
              ),
              if (message.referencedWords.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: message.referencedWords
                      .map(
                        (w) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            w,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.onSurface,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LangSectionBox extends StatelessWidget {
  const _LangSectionBox({
    required this.badge,
    required this.text,
    required this.langCode,
    required this.utteranceId,
    required this.bgColor,
    required this.accentColor,
  });

  final String badge;
  final String text;
  final String langCode;
  final String utteranceId;
  final Color bgColor;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
              ),
              ValueListenableBuilder<String?>(
                valueListenable: SpeechService.instance.activeUtteranceId,
                builder: (context, activeId, _) {
                  final speakingThis = activeId == utteranceId;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => SpeechService.instance.speak(
                      text,
                      languageCode: langCode,
                      utteranceId: utteranceId,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Icon(
                        speakingThis
                            ? Icons.stop_circle_rounded
                            : Icons.volume_up_rounded,
                        size: 17,
                        color: accentColor,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(
            text,
            style: const TextStyle(
              fontSize: 13.8,
              height: 1.42,
              color: Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}
