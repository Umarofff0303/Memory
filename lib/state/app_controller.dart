import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../models/chat_message.dart';
import '../models/deck.dart';
import '../models/generated_text.dart';
import '../models/language_pair.dart';
import '../models/word_entry.dart';
import '../services/gemini_service.dart';
import '../services/secure_key_service.dart';

/// Central application state coordinating SQLite storage, secure API key, and Gemini calls.
class AppController extends ChangeNotifier {
  AppController({
    AppDatabase? database,
    SecureKeyService? keyService,
    GeminiService? geminiService,
  }) : _db = database ?? AppDatabase(),
       _keyService = keyService ?? SecureKeyService(),
       _gemini = geminiService ?? GeminiService();

  final AppDatabase _db;
  final SecureKeyService _keyService;
  final GeminiService _gemini;

  bool _isLoading = true;
  String? _initError;
  LanguagePair _selectedPair = LanguagePair.ruUz;
  List<Deck> _decks = const [];
  List<WordEntry> _words = const [];
  List<GeneratedTextEntry> _generatedTexts = const [];
  String? _apiKey;
  bool _hasCustomApiKey = false;
  final List<ChatMessage> _chatMessages = [];
  int _lastCleanedTextsCount = 0;

  bool get isLoading => _isLoading;
  String? get initError => _initError;
  LanguagePair get selectedPair => _selectedPair;
  List<Deck> get decks => _decks;
  List<WordEntry> get allWords => _words;
  List<GeneratedTextEntry> get generatedTexts => _generatedTexts;
  bool get hasApiKey => (_apiKey ?? '').isNotEmpty;
  bool get hasCustomApiKey => _hasCustomApiKey;
  bool get hasBuiltInApiKey => _builtInApiKey.isNotEmpty;
  String? get apiKey => _apiKey;
  String get activeGeminiModel => _gemini.activeModel;
  List<ChatMessage> get chatMessages => List.unmodifiable(_chatMessages);
  int get lastCleanedTextsCount => _lastCleanedTextsCount;

  String get maskedApiKey {
    final key = _apiKey;
    if (key == null || key.isEmpty) return 'Kiritilmagan';
    if (key.length <= 8) return '••••••••';
    return '${key.substring(0, 4)}••••${key.substring(key.length - 4)}';
  }

  List<WordEntry> wordsForPair(LanguagePair pair) {
    return _words
        .where((w) => pair.matches(w.sourceLang, w.targetLang))
        .toList();
  }

  List<WordEntry> get activePairWords => wordsForPair(_selectedPair);

  Future<void> init() async {
    _isLoading = true;
    _initError = null;
    notifyListeners();
    try {
      await _db.database;
      _lastCleanedTextsCount = await _db.cleanupExpiredGeneratedTexts();
      await Future.wait([
        _reloadDecksAndWords(),
        _reloadGeneratedTexts(),
        _loadApiKey(),
      ]);
    } catch (e) {
      _initError = 'Ma’lumotlar bazasini yuklashda xatolik: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _reloadDecksAndWords() async {
    _decks = await _db.getDecks();
    _words = await _db.getAllWords();
  }

  Future<void> _reloadGeneratedTexts() async {
    _generatedTexts = await _db.getGeneratedTexts();
  }

  /// Optional built-in Gemini API key. Leave empty unless a valid key is embedded.
  static const String _builtInApiKey = '';

  Future<void> _loadApiKey() async {
    // Try user-saved key first; fall back to built-in key only if non-empty.
    String? stored;
    try {
      stored = await _keyService.getApiKey();
    } catch (_) {
      stored = null;
    }
    _hasCustomApiKey = stored != null && stored.isNotEmpty;
    if (_hasCustomApiKey) {
      _apiKey = stored;
    } else if (_builtInApiKey.isNotEmpty) {
      _apiKey = _builtInApiKey;
    } else {
      _apiKey = null;
    }
  }

  void setSelectedPair(LanguagePair pair) {
    if (_selectedPair == pair) return;
    _selectedPair = pair;
    notifyListeners();
  }

  /// Runs 30-day cleanup on `generated_texts` only (never touches `words`).
  Future<int> cleanupExpiredTexts() async {
    final removed = await _db.cleanupExpiredGeneratedTexts();
    _lastCleanedTextsCount = removed;
    await _reloadGeneratedTexts();
    notifyListeners();
    return removed;
  }

  // --- Decks ---

  Future<Deck> createDeck(String title) async {
    final deck = await _db.createDeck(title);
    await _reloadDecksAndWords();
    notifyListeners();
    return deck;
  }

  Future<void> renameDeck(int deckId, String newTitle) async {
    await _db.renameDeck(deckId, newTitle);
    await _reloadDecksAndWords();
    notifyListeners();
  }

  Future<void> deleteDeck(int deckId) async {
    await _db.deleteDeck(deckId);
    await _reloadDecksAndWords();
    notifyListeners();
  }

  // --- Words ---

  Future<WordEntry> addWord({
    required int deckId,
    required LanguagePair pair,
    required String wordSource,
    required String wordTarget,
    String extraNote = '',
    WordStatus status = WordStatus.newWord,
  }) async {
    final now = DateTime.now().toUtc();
    final inserted = await _db.insertWord(
      WordEntry(
        deckId: deckId,
        sourceLang: pair.sourceCode,
        targetLang: pair.targetCode,
        wordSource: wordSource.trim(),
        wordTarget: wordTarget.trim(),
        extraNote: extraNote.trim(),
        status: status,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await _reloadDecksAndWords();
    notifyListeners();
    return inserted;
  }

  Future<List<WordEntry>> addParsedFlashcards({
    required int deckId,
    required LanguagePair pair,
    required List<ParsedFlashcard> cards,
  }) async {
    final now = DateTime.now().toUtc();
    final entries = cards
        .map(
          (card) => WordEntry(
            deckId: deckId,
            sourceLang: pair.sourceCode,
            targetLang: pair.targetCode,
            wordSource: card.wordSource.trim(),
            wordTarget: card.wordTarget.trim(),
            extraNote: card.extraNote.trim(),
            status: WordStatus.newWord,
            createdAt: now,
            updatedAt: now,
          ),
        )
        .toList();
    final inserted = await _db.insertWordsBatch(entries);
    await _reloadDecksAndWords();
    notifyListeners();
    return inserted;
  }

  Future<void> updateWord(WordEntry entry) async {
    await _db.updateWord(entry);
    await _reloadDecksAndWords();
    notifyListeners();
  }

  Future<void> setWordStatus(int wordId, WordStatus status) async {
    await _db.updateWordStatus(wordId, status);
    await _reloadDecksAndWords();
    notifyListeners();
  }

  Future<void> deleteWord(int wordId) async {
    await _db.deleteWord(wordId);
    await _reloadDecksAndWords();
    notifyListeners();
  }

  // --- API Key ---

  Future<void> saveApiKey(String key) async {
    await _keyService.saveApiKey(key);
    await _loadApiKey();
    notifyListeners();
  }

  Future<void> deleteApiKey() async {
    await _keyService.deleteApiKey();
    await _loadApiKey();
    notifyListeners();
  }

  Future<String> testApiKey([String? candidateKey]) async {
    final trimmed = candidateKey?.trim();
    final key = (trimmed != null && trimmed.isNotEmpty)
        ? trimmed
        : (_apiKey ?? '').trim();
    return _gemini.testApiKey(key);
  }

  // --- Gemini AI Features ---

  Future<List<ParsedFlashcard>> parseFlashcardsFromText({
    required String rawText,
    required LanguagePair pair,
  }) async {
    final key = _apiKey ?? '';
    return _gemini.parseFlashcardsFromText(
      apiKey: key,
      rawText: rawText,
      pair: pair,
    );
  }

  Future<GeneratedTextEntry> generateAndSaveStudyText({
    required List<WordEntry> selectedWords,
    required LanguagePair pair,
    required GeneratedTextType textType,
    required String studyLanguageCode,
  }) async {
    final key = _apiKey ?? '';
    final payload = await _gemini.generateStudyText(
      apiKey: key,
      selectedWords: selectedWords,
      pair: pair,
      textType: textType,
      studyLanguageCode: studyLanguageCode,
    );

    final fullContent = payload.translation.isNotEmpty
        ? '${payload.content}\n\n---\nTarjima:\n${payload.translation}'
        : payload.content;

    final entry = GeneratedTextEntry(
      title: '${textType.label}: ${payload.title}',
      content: fullContent,
      languagePair: pair.id,
      usedWordsJson: jsonEncode(
        payload.usedWords.map((e) => e.toJson()).toList(),
      ),
      createdAt: DateTime.now().toUtc(),
    );

    final saved = await _db.insertGeneratedText(entry);
    await _reloadGeneratedTexts();
    notifyListeners();
    return saved;
  }

  Future<void> deleteGeneratedText(int id) async {
    await _db.deleteGeneratedText(id);
    await _reloadGeneratedTexts();
    notifyListeners();
  }

  Future<ChatMessage?> sendChatMessage({
    required String text,
    required List<WordEntry> vocabularyContext,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    final userMsg = ChatMessage(
      isUser: true,
      timestamp: DateTime.now(),
      userText: trimmed,
    );
    _chatMessages.add(userMsg);
    notifyListeners();

    try {
      final reply = await _gemini.sendTutorMessage(
        apiKey: _apiKey ?? '',
        history: _chatMessages.sublist(0, _chatMessages.length - 1),
        userMessage: trimmed,
        vocabularyContext: vocabularyContext,
        activePair: _selectedPair,
      );
      final aiMsg = ChatMessage(
        isUser: false,
        timestamp: DateTime.now(),
        englishText: reply.english,
        russianText: reply.russian,
        uzbekText: reply.uzbek,
        referencedWords: reply.referencedWords,
      );
      _chatMessages.add(aiMsg);
      notifyListeners();
      return aiMsg;
    } catch (e) {
      // Remove the unsent prompt if the request failed so the user can retry cleanly.
      _chatMessages.removeLast();
      notifyListeners();
      rethrow;
    }
  }

  void addLiveVoiceTurn({
    required String transcript,
    required String reply,
    required String languageCode,
  }) {
    final userText = transcript.trim();
    final answer = reply.trim();
    if (userText.isEmpty && answer.isEmpty) return;

    final now = DateTime.now();
    if (userText.isNotEmpty) {
      _chatMessages.add(
        ChatMessage(
          isUser: true,
          isAudio: true,
          timestamp: now,
          userText: userText,
        ),
      );
    }
    if (answer.isNotEmpty) {
      _chatMessages.add(
        ChatMessage(
          isUser: false,
          isAudio: true,
          timestamp: now.add(const Duration(microseconds: 1)),
          englishText: languageCode == 'en' ? answer : '',
          russianText: languageCode == 'ru' ? answer : '',
          uzbekText: languageCode == 'uz' ? answer : '',
        ),
      );
    }
    notifyListeners();
  }

  void clearChat() {
    _chatMessages.clear();
    notifyListeners();
  }
}
