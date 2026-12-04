import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../models/chat_message.dart';
import '../models/generated_text.dart';
import '../models/language_pair.dart';
import '../models/word_entry.dart';
import 'secure_key_service.dart';

/// Structured error thrown by [GeminiService] with user-friendly messages.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.isAuthError = false,
    this.isNetworkError = false,
    this.isRateLimit = false,
  });

  final String message;
  final int? statusCode;
  final bool isAuthError;
  final bool isNetworkError;
  final bool isRateLimit;

  @override
  String toString() => message;
}

/// Editable flashcard draft parsed from raw text by Gemini.
class ParsedFlashcard {
  const ParsedFlashcard({
    required this.wordSource,
    required this.wordTarget,
    this.extraNote = '',
  });

  final String wordSource;
  final String wordTarget;
  final String extraNote;
}

/// Generated study text payload returned by Gemini before saving to SQLite.
class GeneratedTextPayload {
  const GeneratedTextPayload({
    required this.title,
    required this.content,
    required this.translation,
    required this.usedWords,
  });

  final String title;
  final String content;
  final String translation;
  final List<UsedWordRef> usedWords;
}

/// HTTP client for Google Gemini REST API using `dio`.
class GeminiService {
  GeminiService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 60),
              headers: const {'Content-Type': 'application/json'},
            ),
          );

  static const String defaultModel = 'gemini-3.8-flash';
  static const List<String> fallbackModels = [
    'gemini-3.8-flash',
    'gemini-3.7-flash',
    'gemini-3.6-flash',
    'gemini-3.5-flash-lite',
    'gemini-flash-latest',
    'gemini-2.5-flash',
  ];

  static String endpointForModel(String model) =>
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent';

  static const String endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/$defaultModel:generateContent';

  final Dio _dio;
  String _activeModel = defaultModel;

  String get activeModel => _activeModel;

  /// Verifies that [apiKey] can authenticate and receive a response.
  Future<String> testApiKey(String apiKey) async {
    final text = await _generateRawText(
      apiKey: apiKey,
      prompt: 'Reply with exactly: OK',
      generationConfig: const {'maxOutputTokens': 1024},
    );
    return text.trim().isEmpty ? 'OK' : text.trim();
  }

  /// Parses raw pasted text into structured flashcards for [pair].
  Future<List<ParsedFlashcard>> parseFlashcardsFromText({
    required String apiKey,
    required String rawText,
    required LanguagePair pair,
  }) async {
    final cleanInput = rawText.trim();
    if (cleanInput.isEmpty) {
      throw const ApiException('Iltimos, avval matn kiriting.');
    }

    final srcName = LanguagePair.promptLanguageName(pair.sourceCode);
    final tgtName = LanguagePair.promptLanguageName(pair.targetCode);

    final systemPrompt =
        '''
You are a precise bilingual vocabulary extractor and translator.
Target language pair:
- word_source: $srcName (${pair.sourceCode})
- word_target: $tgtName (${pair.targetCode})

Extract useful vocabulary words or short phrases from the user's raw text.
Rules:
1. If the raw text already contains word pairs/definitions in both languages, preserve them cleanly and map each side into word_source ($srcName) and word_target ($tgtName).
2. If the raw text is monolingual (for example a paragraph, dialogue, or word list in one language), extract the key words/phrases (5 to 25 items) and accurately translate each into the other language so word_source is in $srcName and word_target is in $tgtName.
3. Put a brief Uzbek part-of-speech or context note in extra_note (e.g. "Ot", "Fe’l", "Sifat", "Ibora", or a short note).
4. Deduplicate identical entries and return valid JSON matching the schema.
''';

    final responseText = await _generateRawText(
      apiKey: apiKey,
      systemInstruction: systemPrompt,
      prompt: cleanInput,
      generationConfig: const {
        'maxOutputTokens': 8192,
        'responseMimeType': 'application/json',
        'responseSchema': {
          'type': 'OBJECT',
          'properties': {
            'cards': {
              'type': 'ARRAY',
              'items': {
                'type': 'OBJECT',
                'properties': {
                  'word_source': {'type': 'STRING'},
                  'word_target': {'type': 'STRING'},
                  'extra_note': {'type': 'STRING'},
                },
                'required': ['word_source', 'word_target', 'extra_note'],
              },
            },
          },
          'required': ['cards'],
        },
      },
    );

    final jsonMap = _decodeJsonObject(responseText);
    final rawCards = jsonMap['cards'];
    if (rawCards is! List) {
      throw const ApiException(
        'AI javobidan kartochkalar ro‘yxatini o‘qib bo‘lmadi.',
      );
    }

    final results = <ParsedFlashcard>[];
    for (final item in rawCards) {
      if (item is! Map) continue;
      final source = (item['word_source'] ?? '').toString().trim();
      final target = (item['word_target'] ?? '').toString().trim();
      final note = (item['extra_note'] ?? '').toString().trim();
      if (source.isNotEmpty && target.isNotEmpty) {
        results.add(
          ParsedFlashcard(
            wordSource: source,
            wordTarget: target,
            extraNote: note,
          ),
        );
      }
    }

    if (results.isEmpty) {
      throw const ApiException(
        'Matndan birorta ham lug‘at juftligi ajratilmadi.',
      );
    }
    return results;
  }

  /// Generates a reading text weaving in [selectedWords] and highlights used forms.
  Future<GeneratedTextPayload> generateStudyText({
    required String apiKey,
    required List<WordEntry> selectedWords,
    required LanguagePair pair,
    required GeneratedTextType textType,
    required String studyLanguageCode,
  }) async {
    if (selectedWords.isEmpty) {
      throw const ApiException('Kamida bitta so‘z tanlang.');
    }

    final studyLangName = LanguagePair.promptLanguageName(studyLanguageCode);
    final translationCode = studyLanguageCode == pair.sourceCode
        ? pair.targetCode
        : pair.sourceCode;
    final translationLangName = LanguagePair.promptLanguageName(
      translationCode,
    );

    final vocabLines = selectedWords
        .map((w) {
          final studyTerm = w.textForLanguage(studyLanguageCode);
          final transTerm = w.textForLanguage(translationCode);
          final note = w.extraNote.isNotEmpty ? ' (${w.extraNote})' : '';
          return '- $studyTerm = $transTerm$note';
        })
        .join('\n');

    final systemPrompt =
        '''
You are an expert language teacher writing natural reading practice texts.
Write a ${textType.promptDescription} (${textType.label}) in $studyLangName.
Requirements:
1. Naturally incorporate as many of the provided target words as possible (ideally all of them).
2. Keep the text engaging, clear, and around 120-220 words.
3. Provide a faithful translation of the entire text into $translationLangName in `translation`.
4. In `used_words`, list every vocabulary item you actually used in `content`, including:
   - `word`: the original target term in $studyLangName
   - `translation`: its meaning in $translationLangName
   - `matched_forms`: array of the exact substrings/inflected forms as they literally appear inside `content` (case-insensitive match, exact spelling from `content` so the app can highlight them).
Return strict JSON matching the schema.
''';

    final userPrompt =
        '''
Target language for text: $studyLangName
Translation language: $translationLangName
Text type: ${textType.label}

Target vocabulary list:
$vocabLines
''';

    final responseText = await _generateRawText(
      apiKey: apiKey,
      systemInstruction: systemPrompt,
      prompt: userPrompt,
      generationConfig: const {
        'maxOutputTokens': 8192,
        'responseMimeType': 'application/json',
        'responseSchema': {
          'type': 'OBJECT',
          'properties': {
            'title': {'type': 'STRING'},
            'content': {'type': 'STRING'},
            'translation': {'type': 'STRING'},
            'used_words': {
              'type': 'ARRAY',
              'items': {
                'type': 'OBJECT',
                'properties': {
                  'word': {'type': 'STRING'},
                  'translation': {'type': 'STRING'},
                  'matched_forms': {
                    'type': 'ARRAY',
                    'items': {'type': 'STRING'},
                  },
                },
                'required': ['word', 'translation', 'matched_forms'],
              },
            },
          },
          'required': ['title', 'content', 'translation', 'used_words'],
        },
      },
    );

    final jsonMap = _decodeJsonObject(responseText);
    final title = (jsonMap['title'] ?? '').toString().trim();
    final content = (jsonMap['content'] ?? '').toString().trim();
    final translation = (jsonMap['translation'] ?? '').toString().trim();

    if (content.isEmpty) {
      throw const ApiException('AI bo‘sh matn qaytardi. Qayta urinib ko‘ring.');
    }

    final usedRaw = jsonMap['used_words'];
    final usedList = <UsedWordRef>[];
    if (usedRaw is List) {
      for (final item in usedRaw) {
        final ref = UsedWordRef.fromDynamic(item);
        if (ref.word.isNotEmpty || ref.matchedForms.isNotEmpty) {
          usedList.add(ref);
        }
      }
    }

    return GeneratedTextPayload(
      title: title.isEmpty ? textType.label : title,
      content: content,
      translation: translation,
      usedWords: usedList,
    );
  }

  String _buildTutorSystemPrompt({
    required List<WordEntry> vocabularyContext,
    required LanguagePair activePair,
  }) {
    final prioritized = [...vocabularyContext]
      ..sort((a, b) {
        int rank(WordStatus s) {
          switch (s) {
            case WordStatus.hard:
              return 0;
            case WordStatus.newWord:
              return 1;
            case WordStatus.mastered:
              return 2;
          }
        }

        return rank(a.status).compareTo(rank(b.status));
      });

    final contextSlice = prioritized
        .take(50)
        .map((w) {
          return '- ${w.wordSource} ↔ ${w.wordTarget} [${w.sourceLang}-${w.targetLang}, ${w.status.dbValue}]';
        })
        .join('\n');

    return '''
You are a friendly, expert trilingual vocabulary tutor inside the Memory mobile language learning app.
Active language pair selected by the user: ${activePair.displayLabel}.

MANDATORY OUTPUT REQUIREMENT:
Every single reply MUST contain three complete, clear, equivalent sections in ALL THREE languages:
1. `english`: Natural English explanation/reply.
2. `russian`: Natural Russian explanation/reply (Русский).
3. `uzbek`: Natural Uzbek explanation/reply in Latin script (O‘zbekcha).
4. `referenced_words`: List of any saved vocabulary words you used or practiced in this reply.

Use and reinforce words from the user's saved vocabulary list whenever helpful:
${contextSlice.isEmpty ? '(No saved words yet in this pair.)' : contextSlice}
''';
  }

  List<Map<String, Object?>> _buildHistoryContents(List<ChatMessage> history) {
    final recentHistory = history.length > 8
        ? history.sublist(history.length - 8)
        : history;

    final contents = <Map<String, Object?>>[];
    for (final msg in recentHistory) {
      if (msg.isUser) {
        final userText = msg.userText.trim();
        if (userText.isEmpty) continue;
        contents.add({
          'role': 'user',
          'parts': [
            {'text': userText},
          ],
        });
      } else {
        // Ensure multiturn history begins with a user turn.
        if (contents.isEmpty) continue;
        contents.add({
          'role': 'model',
          'parts': [
            {
              'text': jsonEncode({
                'english': msg.englishText,
                'russian': msg.russianText,
                'uzbek': msg.uzbekText,
                'referenced_words': msg.referencedWords,
              }),
            },
          ],
        });
      }
    }
    return contents;
  }

  /// Keeps missing language fields empty so the UI never repeats another
  /// language's text under a false label.
  TrilingualChatReply _parseTrilingualReply(Map<String, dynamic> jsonMap) {
    final english = (jsonMap['english'] ?? '').toString().trim();
    final russian = (jsonMap['russian'] ?? '').toString().trim();
    final uzbek = (jsonMap['uzbek'] ?? '').toString().trim();

    if (english.isEmpty && russian.isEmpty && uzbek.isEmpty) {
      throw const ApiException('AI uch tilli javob qaytarmadi.');
    }

    final refs = <String>[];
    final refsRaw = jsonMap['referenced_words'];
    if (refsRaw is List) {
      for (final item in refsRaw) {
        final s = item.toString().trim();
        if (s.isNotEmpty) refs.add(s);
      }
    }

    return TrilingualChatReply(
      english: english,
      russian: russian,
      uzbek: uzbek,
      referencedWords: refs,
    );
  }

  /// Sends a tutor message and guarantees structured English, Russian, and Uzbek sections.
  Future<TrilingualChatReply> sendTutorMessage({
    required String apiKey,
    required List<ChatMessage> history,
    required String userMessage,
    required List<WordEntry> vocabularyContext,
    required LanguagePair activePair,
  }) async {
    final cleanMsg = userMessage.trim();
    if (cleanMsg.isEmpty) {
      throw const ApiException('Xabar matni bo‘sh bo‘lmasligi kerak.');
    }

    final systemPrompt = _buildTutorSystemPrompt(
      vocabularyContext: vocabularyContext,
      activePair: activePair,
    );
    final contents = _buildHistoryContents(history);
    contents.add({
      'role': 'user',
      'parts': [
        {'text': cleanMsg},
      ],
    });

    final responseText = await _postGenerateContent(
      apiKey: apiKey,
      body: {
        'systemInstruction': {
          'parts': [
            {'text': systemPrompt},
          ],
        },
        'contents': contents,
        'generationConfig': {
          'maxOutputTokens': 4096,
          'responseMimeType': 'application/json',
          'responseSchema': {
            'type': 'OBJECT',
            'properties': {
              'english': {'type': 'STRING'},
              'russian': {'type': 'STRING'},
              'uzbek': {'type': 'STRING'},
              'referenced_words': {
                'type': 'ARRAY',
                'items': {'type': 'STRING'},
              },
            },
            'required': ['english', 'russian', 'uzbek', 'referenced_words'],
          },
        },
      },
    );

    return _parseTrilingualReply(_decodeJsonObject(responseText));
  }

  Future<String> _generateRawText({
    required String apiKey,
    required String prompt,
    String? systemInstruction,
    Map<String, Object?>? generationConfig,
  }) {
    final body = <String, Object?>{
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction.trim()},
          ],
        },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt},
          ],
        },
      ],
      'generationConfig': ?generationConfig,
    };

    return _postGenerateContent(apiKey: apiKey, body: body);
  }

  static bool _isAuthErrorPayload(int? status, Object? data) {
    if (status == 401 || status == 403) return true;
    if (status != 400) return false;
    final msg = (_extractServerErrorMessage(data) ?? '').toLowerCase();
    final reason = (_extractServerErrorReason(data) ?? '').toLowerCase();
    return reason.contains('api_key') ||
        msg.contains('api key') ||
        msg.contains('api_key') ||
        msg.contains('permission');
  }

  bool _isModelUnavailableError(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    if (_isAuthErrorPayload(status, data) || status == 429) {
      return false;
    }
    final msg = (_extractServerErrorMessage(data) ?? '').toLowerCase();
    return status == 404 ||
        msg.contains('no longer available') ||
        msg.contains('is not found') ||
        msg.contains('not found for api version') ||
        msg.contains('not supported for generatecontent') ||
        msg.contains('unknown model') ||
        msg.contains('deprecated');
  }

  Future<String> _postGenerateContent({
    required String apiKey,
    required Map<String, Object?> body,
  }) async {
    final cleanKey = normalizeApiKey(apiKey);
    if (cleanKey.isEmpty) {
      throw const ApiException(
        'Gemini API kaliti kiritilmagan. Sozlamalardan shaxsiy kalitingizni kiriting.',
        isAuthError: true,
      );
    }

    final modelsToTry = <String>[
      _activeModel,
      ...fallbackModels.where((m) => m != _activeModel),
    ];

    DioException? lastModelError;
    for (var modelIndex = 0; modelIndex < modelsToTry.length; modelIndex++) {
      final model = modelsToTry[modelIndex];
      final attemptsForModel = modelIndex == 0 ? 2 : 1;

      for (var attempt = 0; attempt < attemptsForModel; attempt++) {
        try {
          final response = await _dio.post<Map<String, dynamic>>(
            endpointForModel(model),
            data: body,
            options: Options(
              headers: {
                'x-goog-api-key': cleanKey,
                'Content-Type': 'application/json',
              },
            ),
          );

          final data = response.data;
          if (data == null) {
            throw const ApiException('Gemini serveridan bo‘sh javob keldi.');
          }
          _activeModel = model;
          return extractTextFromResponse(data);
        } on ApiException {
          rethrow;
        } on DioException catch (e) {
          if (_isModelUnavailableError(e) ||
              e.response?.statusCode == 429) {
            lastModelError = e;
            break;
          }
          if (_isTransientServerError(e)) {
            lastModelError = e;
            if (attempt + 1 < attemptsForModel) {
              await Future<void>.delayed(_retryDelay(e, attempt));
              continue;
            }
            // 5xx overload can be model-specific; try the next supported model.
            break;
          }
          if (_isTransientConnectionError(e) &&
              attempt + 1 < attemptsForModel) {
            await Future<void>.delayed(_retryDelay(e, attempt));
            continue;
          }
          throw _mapDioException(e);
        } catch (e) {
          throw ApiException('Kutilmagan xatolik yuz berdi: $e');
        }
      }
    }

    final lastError = lastModelError;
    if (lastError == null) {
      throw const ApiException('Gemini uchun ishlaydigan model topilmadi.');
    }
    throw _mapDioException(lastError);
  }

  bool _isTransientServerError(DioException e) {
    final status = e.response?.statusCode;
    return status != null && status >= 500 && status <= 599;
  }

  bool _isTransientConnectionError(DioException e) {
    return e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.transformTimeout ||
        e.type == DioExceptionType.connectionError;
  }

  Duration _retryDelay(DioException e, int attempt) {
    final retryAfter = e.response?.headers.value('retry-after');
    final seconds = int.tryParse(retryAfter ?? '');
    if (seconds != null) {
      return Duration(seconds: seconds.clamp(1, 4).toInt());
    }
    return Duration(milliseconds: attempt == 0 ? 900 : 1800);
  }

  /// Extracts generated text parts from a Gemini `generateContent` JSON payload.
  static String extractTextFromResponse(Map<String, dynamic> data) {
    final promptFeedback = data['promptFeedback'];
    if (promptFeedback is Map && promptFeedback['blockReason'] != null) {
      throw ApiException(
        'So‘rov xavfsizlik filtri tomonidan bloklandi (${promptFeedback['blockReason']}).',
      );
    }

    final candidates = data['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const ApiException(
        'Gemini javob nomzodini qaytarmadi. Qayta urinib ko‘ring.',
      );
    }

    final first = candidates.first;
    if (first is! Map) {
      throw const ApiException('Gemini javob formati noto‘g‘ri.');
    }

    final finishReason = first['finishReason']?.toString();
    final content = first['content'];
    if (content is! Map || content['parts'] is! List) {
      if (finishReason != null && finishReason != 'STOP') {
        throw ApiException('Javob to‘xtatildi: $finishReason');
      }
      throw const ApiException('Gemini javobida matn topilmadi.');
    }

    final buffer = StringBuffer();
    for (final part in content['parts'] as List) {
      if (part is Map && part['thought'] != true && part['text'] is String) {
        buffer.write(part['text'] as String);
      }
    }

    final combined = buffer.toString().trim();
    if (combined.isEmpty) {
      throw const ApiException('Gemini bo‘sh matn qaytardi.');
    }
    return combined;
  }

  static Map<String, dynamic> _decodeJsonObject(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned.replaceFirst(RegExp(r'^```(?:json)?\s*'), '');
      cleaned = cleaned.replaceFirst(RegExp(r'\s*```$'), '');
      cleaned = cleaned.trim();
    }

    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start >= 0 && end > start) {
      cleaned = cleaned.substring(start, end + 1);
    }

    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Handled below with user-friendly message.
    }
    throw const ApiException(
      'AI javobi kutilgan JSON ko‘rinishida kelmadi. Qayta urinib ko‘ring.',
    );
  }

  static ApiException _mapDioException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiException(
          'Gemini serveri javobi kechikdi (timeout). Internet tezligini tekshirib qayta urining.',
          isNetworkError: true,
        );
      case DioExceptionType.connectionError:
        return const ApiException(
          'Internet aloqasi yo‘q yoki Gemini serveriga ulanib bo‘lmadi.',
          isNetworkError: true,
        );
      case DioExceptionType.cancel:
        return const ApiException('So‘rov bekor qilindi.');
      case DioExceptionType.badCertificate:
        return const ApiException(
          'SSL sertifikat tekshiruvida xatolik yuz berdi.',
          isNetworkError: true,
        );
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
        final status = e.response?.statusCode;
        final data = e.response?.data;
        final serverMsg = _extractServerErrorMessage(data);
        if (status == 400 || status == 401 || status == 403) {
          final isKeyIssue = _isAuthErrorPayload(status, data);
          final fallbackMsg = serverMsg != null
              ? 'So‘rov xatosi ($status): $serverMsg'
              : 'So‘rov yoki API kalitida xatolik ($status). Sozlamalardan tekshiring.';
          return ApiException(
            isKeyIssue
                ? 'Gemini API kaliti noto‘g‘ri yoki ruxsati yo‘q ($status). Sozlamalardan kalitni tekshiring.'
                : fallbackMsg,
            statusCode: status,
            isAuthError: isKeyIssue,
          );
        }
        if (status == 429) {
          return ApiException(
            'Gemini API limiti (quota) tugadi yoki so‘rovlar juda tez yuborildi (429). Biroz kuting.',
            statusCode: status,
            isRateLimit: true,
          );
        }
        if (status != null && status >= 500) {
          return ApiException(
            'Gemini serverida vaqtinchalik xatolik ($status). Birozdan keyin urinib ko‘ring.',
            statusCode: status,
          );
        }
        return ApiException(
          serverMsg != null
              ? 'API xatosi: $serverMsg'
              : 'Tarmoq xatosi: ${e.message ?? 'ulanishda muammo'}',
          statusCode: status,
          isNetworkError: status == null,
        );
    }
  }

  static String? _extractServerErrorMessage(Object? data) {
    if (data is Map) {
      final err = data['error'];
      if (err is Map && err['message'] != null) {
        return err['message'].toString().trim();
      }
      if (data['message'] != null) {
        return data['message'].toString().trim();
      }
    } else if (data is String && data.trim().isNotEmpty) {
      return data.trim();
    }
    return null;
  }

  static String? _extractServerErrorReason(Object? data) {
    if (data is Map) {
      final err = data['error'];
      if (err is Map) {
        final details = err['details'];
        if (details is List) {
          for (final item in details) {
            if (item is Map && item['reason'] != null) {
              return item['reason'].toString().trim();
            }
          }
        }
        if (err['status'] != null) {
          return err['status'].toString().trim();
        }
      }
    }
    return null;
  }
}
