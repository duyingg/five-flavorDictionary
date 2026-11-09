import '../../domain/sentence_note.dart';

abstract final class SentenceNoteCodec {
  static SentenceNote decode(Map<String, dynamic> json) => SentenceNote(
        id: json['id'] as String,
        character: json['character'] as String,
        content: json['content'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  static Map<String, dynamic> encode(SentenceNote value) => {
        'id': value.id,
        'character': value.character,
        'content': value.content,
        'createdAt': value.createdAt.toIso8601String(),
      };
}
