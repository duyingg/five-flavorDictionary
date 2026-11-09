import 'polyphonic_lesson.dart';

abstract interface class PolyphonicLessonRepository {
  Future<List<PolyphonicLesson>> all();
}
