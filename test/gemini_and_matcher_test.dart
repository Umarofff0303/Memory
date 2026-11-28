import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memory_vocab/models/generated_text.dart';
import 'package:memory_vocab/models/language_pair.dart';
import 'package:memory_vocab/models/word_entry.dart';
import 'package:memory_vocab/services/gemini_service.dart';
import 'package:memory_vocab/utils/answer_matcher.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

ResponseBody _geminiJsonBody(Map<String, Object?> payload) {
  final envelope = {
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': jsonEncode(payload)},
          ],
        },
        'finishReason': 'STOP',
      },
    ],
  };
  return ResponseBody.fromString(
    jsonEncode(envelope),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  test('AnswerMatcher normalizes apostrophes, synonyms, and parentheticals', () {
    expect(
      AnswerMatcher.isMatch(userInput: "o'qimoq", expectedAnswer: 'o‘qimoq'),
      isTrue,
    );
    expect(
      AnswerMatcher.isMatch(
        userInput: 'забор',
        expectedAnswer: 'забор, ограда',
      ),
      isTrue,
    );
    expect(
      AnswerMatcher.isMatch(
        userInput: 'стоянка',
        expectedAnswer: 'стоянка (автостоянка)',
      ),
      isTrue,
    );
    expect(
      AnswerMatcher.isMatch(
        userInput: 'ko‘rsatmoq',
        expectedAnswer: '(xizmat) ko‘rsatmoq',
      ),
      isTrue,
    );
    expect(
      AnswerMatcher.isMatch(userInput: 'wrong', expectedAnswer: 'bog‘'),
      isFalse,
    );
  });

  test('GeminiService parses flashcards, generated texts, and trilingual chat',
      () async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      final body = options.data as Map;
      final promptText = body.toString();

      if (promptText.contains('cards')) {
        return _geminiJsonBody({
          'cards': [
            {
              'word_source': 'crosswalk',
              'word_target': 'piyodalar o‘tish joyi',
              'extra_note': 'Ot',
            },
          ],
        });
      }

      if (promptText.contains('used_words')) {
        return _geminiJsonBody({
          'title': 'Morning Walk',
          'content': 'I walked past the bog‘ near the svetofor.',
          'translation': 'Men svetofor yonidagi bog‘ oldidan o‘tdim.',
          'used_words': [
            {
              'word': 'bog‘',
              'translation': 'сад',
              'matched_forms': ['bog‘'],
            },
          ],
        });
      }

      return _geminiJsonBody({
        'english': 'Great job practicing!',
        'russian': 'Отличная практика!',
        'uzbek': 'Mashq qilishda davom eting!',
        'referenced_words': ['bog‘'],
      });
    });

    final service = GeminiService(dio: dio);

    final cards = await service.parseFlashcardsFromText(
      apiKey: 'test-key',
      rawText: 'crosswalk',
      pair: LanguagePair.enUz,
    );
    expect(cards.length, 1);
    expect(cards.first.wordSource, 'crosswalk');
    expect(cards.first.wordTarget, 'piyodalar o‘tish joyi');

    final now = DateTime.now().toUtc();
    final text = await service.generateStudyText(
      apiKey: 'test-key',
      selectedWords: [
        WordEntry(
          deckId: 1,
          sourceLang: 'ru',
          targetLang: 'uz',
          wordSource: 'сад',
          wordTarget: 'bog‘',
          createdAt: now,
          updatedAt: now,
        ),
      ],
      pair: LanguagePair.ruUz,
      textType: GeneratedTextType.shortStory,
      studyLanguageCode: 'uz',
    );
    expect(text.title, 'Morning Walk');
    expect(text.usedWords.first.word, 'bog‘');

    final chat = await service.sendTutorMessage(
      apiKey: 'test-key',
      history: const [],
      userMessage: 'Help me practice',
      vocabularyContext: const [],
      activePair: LanguagePair.ruUz,
    );
    expect(chat.english, isNotEmpty);
    expect(chat.russian, isNotEmpty);
    expect(chat.uzbek, isNotEmpty);
    expect(chat.referencedWords, contains('bog‘'));

    // Also test audio chat request serialization with transcript extraction
    final dioAudio = Dio();
    dioAudio.httpClientAdapter = _StubAdapter((options) async {
      final body = options.data as Map;
      final contents = body['contents'] as List;
      final lastParts = contents.last['parts'] as List;
      expect(lastParts.first['inlineData']['mimeType'], 'audio/mp4');
      return _geminiJsonBody({
        'transcript': 'Привет, где светофор?',
        'english': 'Hello! The traffic light is ahead.',
        'russian': 'Привет! Светофор впереди.',
        'uzbek': 'Salom! Svetofor oldinda.',
        'referenced_words': ['светофор'],
      });
    });
    final audioService = GeminiService(dio: dioAudio);
    final audioReply = await audioService.sendAudioTutorMessage(
      apiKey: 'test-key',
      history: const [],
      audioBytes: const [1, 2, 3, 4],
      mimeType: 'audio/mp4',
      vocabularyContext: const [],
      activePair: LanguagePair.ruUz,
    );
    expect(audioReply.transcript, 'Привет, где светофор?');
    expect(audioReply.reply.russian, contains('Светофор'));
    // Verify default model is gemini-3.8-flash and automatic fallback works if a model returns unavailable
    final dioFallback = Dio();
    final requestedUrls = <String>[];
    dioFallback.httpClientAdapter = _StubAdapter((options) async {
      requestedUrls.add(options.uri.toString());
      if (requestedUrls.length == 1) {
        return ResponseBody.fromString(
          jsonEncode({
            'error': {
              'message':
                  'This model models/gemini-3.8-flash is not found or deprecated',
            },
          }),
          404,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'OK'},
                ],
              },
              'finishReason': 'STOP',
            },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });
    final fallbackService = GeminiService(dio: dioFallback);
    final okText = await fallbackService.testApiKey('test-key');
    expect(okText, 'OK');
    expect(requestedUrls.first, contains('gemini-3.8-flash'));
    expect(requestedUrls.length, 2);
  });

  test('GeminiService surfaces clear ApiException on missing key or 401',
      () async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      return ResponseBody.fromString(
        jsonEncode({
          'error': {'message': 'API key not valid'},
        }),
        401,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });

    final service = GeminiService(dio: dio);

    await expectLater(
      () => service.testApiKey(''),
      throwsA(isA<ApiException>().having((e) => e.isAuthError, 'auth', isTrue)),
    );

    await expectLater(
      () => service.testApiKey('invalid-key'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.isAuthError, 'auth', isTrue),
      ),
    );
  });
}
