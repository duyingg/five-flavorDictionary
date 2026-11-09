class SentenceNote {
  const SentenceNote({
    required this.id,
    required this.character,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String character;
  final String content;
  final DateTime createdAt;
}
