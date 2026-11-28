/// Chat message used in the trilingual "AI Chat" tab.
class ChatMessage {
  const ChatMessage({
    required this.isUser,
    required this.timestamp,
    this.isAudio = false,
    this.userText = '',
    this.englishText = '',
    this.russianText = '',
    this.uzbekText = '',
    this.referencedWords = const [],
  });

  final bool isUser;
  final DateTime timestamp;
  final bool isAudio;
  final String userText;
  final String englishText;
  final String russianText;
  final String uzbekText;
  final List<String> referencedWords;
}

/// Structured trilingual response parsed from Gemini.
class TrilingualChatReply {
  const TrilingualChatReply({
    required this.english,
    required this.russian,
    required this.uzbek,
    this.referencedWords = const [],
  });

  final String english;
  final String russian;
  final String uzbek;
  final List<String> referencedWords;
}

/// Result returned when the user sends a voice recording to Gemini Audio Chat.
class AudioChatReply {
  const AudioChatReply({
    required this.transcript,
    required this.reply,
  });

  final String transcript;
  final TrilingualChatReply reply;
}
