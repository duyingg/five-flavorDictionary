import '../../domain/polyphonic_lesson.dart';

abstract final class PolyphonicLessonCodec {
  static PolyphonicLesson decode(Map<String, dynamic> json) => PolyphonicLesson(
        level: json['level'] as int,
        character: json['character'] as String,
        readings: List<String>.from(json['readings'] as List),
        phrases: List<String>.from(json['phrases'] as List),
        meanings: List<String>.from(json['meanings'] as List? ?? const []),
      );
}
