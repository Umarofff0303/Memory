/// Vocabulary deck persisted in the `decks` SQLite table.
class Deck {
  const Deck({
    this.id,
    required this.title,
    required this.createdAt,
  });

  final int? id;
  final String title;
  final DateTime createdAt;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory Deck.fromMap(Map<String, Object?> map) {
    return Deck(
      id: map['id'] as int?,
      title: (map['title'] as String? ?? '').trim(),
      createdAt: DateTime.parse(map['created_at'] as String).toUtc(),
    );
  }

  Deck copyWith({
    int? id,
    String? title,
    DateTime? createdAt,
  }) {
    return Deck(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
