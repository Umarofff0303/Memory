import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../models/chat_message.dart';
import '../models/word_entry.dart';
import '../services/gemini_service.dart';
import '../services/gemini_live_service.dart';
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
    required this.isActive,
  });

  final AppController controller;
  final VoidCallback onOpenSettings;
  final bool isActive;

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> with WidgetsBindingObserver {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  _TutorMode _mode = _TutorMode.text;
  bool _onlyHardAndNew = true;
  bool _sending = false;
  bool _startingLive = false;
  String? _error;

  // Live microphone stream state. Audio is sent as PCM frames, never as a file.
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _audioSub;
  Timer? _recordTimer;
  GeminiLiveService? _liveService;
  Future<void>? _stopFuture;
  bool _isLive = false;
  int _liveStartId = 0;
  int _recordSeconds = 0;
  late String _voiceReplyLang; // 'ru' | 'en' | 'uz'
  String _liveUserTranscript = '';
  String _liveAssistantTranscript = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _voiceReplyLang = widget.controller.selectedPair.targetCode;
  }

  @override
  void didUpdateWidget(covariant ChatTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive) {
      unawaited(_stopLiveConversation());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_stopLiveConversation());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_shutdownVoiceSession());
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _shutdownVoiceSession() async {
    _liveStartId++;
    await _stopLiveConversation();
    await _disposeRecorder();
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

  String _appendTranscript(String current, String chunk) {
    if (chunk.isEmpty) return current;
    if (current.isEmpty) return chunk.trimLeft();
    final trimmedChunk = chunk.trim();
    if (trimmedChunk.isEmpty) {
      return current.endsWith(' ') ? current : '$current ';
    }
    final trimmedCurrent = current.trim();
    if (trimmedCurrent.isEmpty) return chunk.trimLeft();
    if (trimmedChunk.startsWith(trimmedCurrent)) return chunk.trimLeft();
    if (trimmedCurrent.endsWith(trimmedChunk)) return current;

    final startsWithPunct = RegExp(r'^[,.;:!?%)\]}]').hasMatch(trimmedChunk);
    if (startsWithPunct) {
      return '${current.trimRight()}${chunk.trimLeft()}';
    }
    final needsSpace =
        RegExp(r'\s$').hasMatch(current) ||
        RegExp(r'^\s').hasMatch(chunk) ||
        RegExp(r'[.!?]$').hasMatch(trimmedCurrent);
    if (needsSpace) {
      return '${current.trimRight()} ${chunk.trimLeft()}';
    }
    return '$current${chunk.trimLeft()}';
  }

  void _onLiveInputTranscript(String text) {
    if (!mounted) return;
    setState(() {
      _liveUserTranscript = _appendTranscript(_liveUserTranscript, text);
    });
    _scrollToBottom();
  }

  void _onLiveOutputTranscript(String text) {
    if (!mounted) return;
    setState(() {
      _liveAssistantTranscript = _appendTranscript(
        _liveAssistantTranscript,
        text,
      );
    });
    _scrollToBottom();
  }

  void _onLiveTurnComplete() {
    _persistLiveDrafts();
    if (!mounted) return;
    setState(() {
      _liveUserTranscript = '';
      _liveAssistantTranscript = '';
    });
    _scrollToBottom();
  }

  void _persistLiveDrafts() {
    final userText = _liveUserTranscript.trim();
    final answer = _liveAssistantTranscript.trim();
    if (userText.isEmpty && answer.isEmpty) return;
    widget.controller.addLiveVoiceTurn(
      transcript: userText,
      reply: answer,
      languageCode: _voiceReplyLang,
    );
  }

  void _onLiveError(Object error) {
    if (!mounted) return;
    setState(() => _error = 'Jonli audio xatosi: $error');
    unawaited(_stopLiveConversation());
  }

  void _switchMode(_TutorMode mode) {
    if (_mode == mode) return;
    if (_isLive || _startingLive || _liveService != null) {
      unawaited(_stopLiveConversation());
    }
    setState(() => _mode = mode);
  }

  Future<void> _send([String? presetText]) async {
    final text = (presetText ?? _inputCtrl.text).trim();
    if (text.isEmpty || _sending || _isLive) return;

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

  String _liveSystemInstruction() {
    final pair = widget.controller.selectedPair;
    final languageName = switch (_voiceReplyLang) {
      'ru' => 'Russian',
      'en' => 'English',
      _ => 'Uzbek',
    };
    final words = _contextWords()
        .take(30)
        .map((word) {
          final aligned = word.alignedForPair(pair);
          return '${aligned.prompt} — ${aligned.answer}';
        })
        .join('; ');
    return '''
You are Memory, a friendly and patient language tutor.
Have a natural, short spoken conversation. Understand the user in Uzbek, Russian, or English.
Speak your answers only in $languageName. Keep each spoken answer concise and clear. Ask one simple follow-up question when useful.
Help the user practice these vocabulary pairs when it fits naturally: $words
Do not read the language names, instructions, or vocabulary list aloud.
''';
  }

  Future<void> _startLiveConversation() async {
    if (_sending || _startingLive || _isLive || _stopFuture != null) return;
    final startId = ++_liveStartId;
    setState(() {
      _error = null;
      _startingLive = true;
    });

    try {
      await SpeechService.instance.stop();
      if (!mounted || startId != _liveStartId) return;
      if (!widget.controller.hasApiKey) {
        throw const ApiException(
          'Gemini API kalitini Sozlamalardan kiriting.',
          isAuthError: true,
        );
      }
      final rec = _ensureRecorder();
      final permitted = await rec.hasPermission();
      if (!mounted || startId != _liveStartId) return;
      if (!permitted) {
        throw const ApiException(
          'Mikrofon ruxsati berilmadi. Android sozlamalaridan ruxsat bering.',
        );
      }

      setState(() => _sending = true);
      final live = GeminiLiveService(
        apiKey: widget.controller.apiKey ?? '',
        systemInstruction: _liveSystemInstruction(),
        onInputTranscript: _onLiveInputTranscript,
        onOutputTranscript: _onLiveOutputTranscript,
        onTurnComplete: _onLiveTurnComplete,
        onError: _onLiveError,
      );
      _liveService = live;
      await live.start();
      if (!mounted || startId != _liveStartId) {
        await live.stop();
        if (identical(_liveService, live)) _liveService = null;
        return;
      }

      final audioStream = await rec.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          autoGain: true,
          echoCancel: true,
          noiseSuppress: true,
        ),
      );
      if (!mounted || startId != _liveStartId) {
        try {
          await rec.stop();
        } catch (_) {}
        await live.stop();
        if (identical(_liveService, live)) _liveService = null;
        return;
      }

      await _audioSub?.cancel();
      _audioSub = audioStream.listen(
        live.sendAudio,
        onError: (Object error) => _onLiveError(error),
      );
      setState(() {
        _isLive = true;
        _startingLive = false;
        _sending = false;
        _recordSeconds = 0;
      });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isLive) return;
        setState(() => _recordSeconds++);
      });
      _scrollToBottom();
    } on ApiException catch (e) {
      if (mounted && startId == _liveStartId) {
        setState(() => _error = e.message);
      }
      await _stopLiveConversation();
    } on MissingPluginException {
      if (mounted && startId == _liveStartId) {
        setState(
          () => _error = 'Mikrofon ushbu muhitda qo‘llab-quvvatlanmaydi.',
        );
      }
      await _stopLiveConversation();
    } catch (e) {
      if (mounted && startId == _liveStartId) {
        setState(() => _error = 'Jonli suhbatni ochishda xatolik: $e');
      }
      await _stopLiveConversation();
    } finally {
      if (mounted && startId == _liveStartId) {
        setState(() {
          _sending = false;
          _startingLive = false;
        });
      }
    }
  }

  Future<void> _stopLiveConversation() {
    return _stopFuture ??= _performLiveStop().whenComplete(() {
      _stopFuture = null;
    });
  }

  Future<void> _performLiveStop() async {
    _liveStartId++;
    _recordTimer?.cancel();
    try {
      await _recorder?.stop();
    } catch (_) {}
    final audioSub = _audioSub;
    _audioSub = null;
    try {
      await audioSub?.cancel();
    } catch (_) {}
    _persistLiveDrafts();
    final live = _liveService;
    _liveService = null;
    try {
      await live?.stop();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _isLive = false;
        _startingLive = false;
        _sending = false;
        _recordSeconds = 0;
        _liveUserTranscript = '';
        _liveAssistantTranscript = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final contextPool = _contextWords();
    final messages = ctrl.chatMessages;

    return Column(
      children: [
        // Top header strip with Matn | Ovoz toggle
        Container(
          width: double.infinity,
          color: AppTheme.surfaceContainerLowest,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              // Matn / Ovoz segmented toggle.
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
                      onTap: () => _switchMode(_TutorMode.text),
                    ),
                    _ModePill(
                      icon: Icons.graphic_eq_rounded,
                      label: 'Ovoz',
                      selected: _mode == _TutorMode.audio,
                      onTap: () => _switchMode(_TutorMode.audio),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${contextPool.length} so‘z',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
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
                      onPressed: _sending && _mode == _TutorMode.text
                          ? null
                          : () async {
                              // Stop first: stopping can persist an unfinished voice
                              // turn, which must not reappear after the user clears chat.
                              if (_isLive ||
                                  _startingLive ||
                                  _liveService != null) {
                                await _stopLiveConversation();
                              }
                              await SpeechService.instance.stop();
                              if (!mounted) return;
                              ctrl.clearChat();
                              setState(() {
                                _liveUserTranscript = '';
                                _liveAssistantTranscript = '';
                              });
                            },
                    ),
                ],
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
                const Icon(
                  Icons.key_off_rounded,
                  size: 18,
                  color: AppTheme.hardWordColor,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'AI suhbat uchun Gemini API kalitini kiriting.',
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
    final voiceMessages = messages.where((message) => message.isAudio).toList();
    final transcriptWidgets = <Widget>[];
    for (final message in voiceMessages) {
      if (transcriptWidgets.isNotEmpty) {
        transcriptWidgets.add(const SizedBox(height: 10));
      }
      if (message.isUser && message.userText.isNotEmpty) {
        transcriptWidgets.add(
          _LiveTranscriptCard(
            icon: Icons.mic_rounded,
            label: 'Siz',
            text: message.userText,
            color: AppTheme.surfaceContainerLow,
          ),
        );
      } else if (!message.isUser &&
          (message.englishText.isNotEmpty ||
              message.russianText.isNotEmpty ||
              message.uzbekText.isNotEmpty)) {
        transcriptWidgets.add(_TrilingualAiBubble(message: message));
      }
    }
    if (_liveUserTranscript.isNotEmpty) {
      if (transcriptWidgets.isNotEmpty) {
        transcriptWidgets.add(const SizedBox(height: 10));
      }
      transcriptWidgets.add(
        _LiveTranscriptCard(
          icon: Icons.mic_rounded,
          label: 'Siz',
          text: _liveUserTranscript,
          color: AppTheme.surfaceContainerLow,
        ),
      );
    }
    if (_liveAssistantTranscript.isNotEmpty) {
      if (transcriptWidgets.isNotEmpty) {
        transcriptWidgets.add(const SizedBox(height: 10));
      }
      transcriptWidgets.add(
        _LiveTranscriptCard(
          icon: Icons.graphic_eq_rounded,
          label: 'AI • ${_voiceReplyLang.toUpperCase()}',
          text: _liveAssistantTranscript,
          color: const Color(0xFFEFF6FF),
        ),
      );
    }
    final hasConversation = transcriptWidgets.isNotEmpty;

    final mm = (_recordSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (_recordSeconds % 60).toString().padLeft(2, '0');

    return Column(
      children: [
        // Audio reply language selector bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              const Padding(
                padding: EdgeInsets.only(right: 2),
                child: Text(
                  'AI ovoz tili:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final entry in const [
                ('ru', 'RU'),
                ('en', 'EN'),
                ('uz', 'UZ'),
              ])
                ChoiceChip(
                  label: Text(entry.$2, style: const TextStyle(fontSize: 11.5)),
                  selected: _voiceReplyLang == entry.$1,
                  visualDensity: VisualDensity.compact,
                  onSelected: _isLive || _sending
                      ? null
                      : (_) => setState(() => _voiceReplyLang = entry.$1),
                ),
            ],
          ),
        ),
        // Live transcript and native Gemini voice response
        Expanded(
          child: hasConversation
              ? ListView(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  children: transcriptWidgets,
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
                          'Jonli ovozli suhbat',
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Gapiring — Memory tanlangan tilda ovozli javob beradi. Ovoz yozuvi qurilmada saqlanmaydi.',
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
        // Live voice controls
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
              GestureDetector(
                onTap: _isLive || _startingLive
                    ? _stopLiveConversation
                    : (_sending ? null : _startLiveConversation),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _sending || _startingLive
                        ? AppTheme.secondary
                        : (_isLive ? AppTheme.primary : AppTheme.tertiary),
                    boxShadow: [
                      BoxShadow(
                        color: (_isLive ? AppTheme.primary : AppTheme.tertiary)
                            .withValues(alpha: 0.28),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: _sending || _startingLive
                      ? const Padding(
                          padding: EdgeInsets.all(23),
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          _isLive ? Icons.stop_rounded : Icons.mic_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _startingLive
                    ? 'Ulanmoqda... bekor qilish uchun bosing'
                    : (_sending
                          ? 'Oldingi javob tayyorlanmoqda...'
                          : (_isLive
                                ? 'Jonli suhbat • $mm:$ss • Gapiring, AI javob beradi'
                                : 'Jonli suhbatni boshlash uchun bosing')),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _isLive ? AppTheme.primary : AppTheme.onSurface,
                ),
              ),
              if (_isLive) ...[
                const SizedBox(height: 3),
                const Text(
                  'Tugatish uchun tugmani yana bosing',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ],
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
                      'Uch tilli AI yordamchi',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Lug‘atingizdagi so‘zlar bilan mashq qiling. Javoblar uch tilda chiqadi.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.onSurfaceVariant,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ...[
                      'Qiyin so‘zlarimdan savol ber',
                      'Qisqa dialog qilaylik',
                    ].map(
                      (starter) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: OutlinedButton.icon(
                          onPressed: _sending ? null : () => _send(starter),
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 17,
                          ),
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
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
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
              Expanded(
                child: TextField(
                  controller: _inputCtrl,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: 'Savol yozing (istalgan tilda)...',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                onPressed: _sending || _isLive ? null : () => _send(),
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
          color: selected
              ? AppTheme.surfaceContainerLowest
              : Colors.transparent,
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
    final sections = <Widget>[];
    void addSection({
      required String text,
      required String badge,
      required String languageCode,
      required String suffix,
      required Color background,
      required Color accent,
    }) {
      if (text.trim().isEmpty) return;
      if (sections.isNotEmpty) sections.add(const SizedBox(height: 8));
      sections.add(
        _LangSectionBox(
          badge: badge,
          text: text,
          langCode: languageCode,
          utteranceId: 'chat_${msgKey}_$suffix',
          bgColor: background,
          accentColor: accent,
        ),
      );
    }

    addSection(
      text: message.englishText,
      badge: 'EN • English',
      languageCode: 'en',
      suffix: 'en',
      background: const Color(0xFFEFF6FF),
      accent: const Color(0xFF1D4ED8),
    );
    addSection(
      text: message.russianText,
      badge: 'RU • Русский',
      languageCode: 'ru',
      suffix: 'ru',
      background: const Color(0xFFF0FDFA),
      accent: const Color(0xFF0F766E),
    );
    addSection(
      text: message.uzbekText,
      badge: 'UZ • O‘zbekcha',
      languageCode: 'uz',
      suffix: 'uz',
      background: const Color(0xFFECFDF5),
      accent: const Color(0xFF047857),
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...sections,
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
              FutureBuilder<bool>(
                future: SpeechService.instance.canSpeak(langCode),
                builder: (context, availability) {
                  if (availability.data != true) return const SizedBox.shrink();
                  return ValueListenableBuilder<String?>(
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

class _LiveTranscriptCard extends StatelessWidget {
  const _LiveTranscriptCard({
    required this.icon,
    required this.label,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppTheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: AppTheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
