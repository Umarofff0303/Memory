# Memory Vocab (Flutter + SQLite + Gemini AI)

An offline-first vocabulary, reading, and speech-practice Flutter mobile application powered by local SQLite storage and optional Gemini / Gemini Live AI features.

## Features

- **Offline Vocabulary & Texts (`sqflite`)** — Save words, reading texts, and flashcards locally with persistent progress.
- **Voice & Pronunciation** — Integrated Text-to-Speech (`flutter_tts`) and audio recording (`record`).
- **Gemini AI & Live Assistant** — AI conversation practice and smart flashcard import (`gemini_service.dart`, `gemini_live_service.dart`).
- **Secure Key Storage** — API keys stored securely on-device using `flutter_secure_storage`.
- **Interactive Study Games** — Built-in practice games (`games_tab.dart`) alongside structured study tabs.

## Tech Stack

- **Framework:** Flutter / Dart (`sdk: ^3.14.0`)
- **Storage & Security:** `sqflite`, `path_provider`, `flutter_secure_storage`
- **Networking & Audio:** `dio`, `flutter_tts`, `record`

## Run Locally

```bash
flutter pub get
flutter test
flutter run
```

> See also the refined study-app iteration: [Memory2](https://github.com/Umarofff0303/Memory2).
