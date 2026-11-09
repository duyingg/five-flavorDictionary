import 'dart:math';

import '../../core/language/pinyin_utils.dart';
import 'character_visibility.dart';
import 'dictionary_entry.dart';
import 'polyphonic_lesson.dart';
import 'script.dart';

String polyphonicReadingKey(String value) =>
    '${PinyinUtils.initialOf(value)}|${PinyinUtils.finalOf(value)}|${PinyinUtils.toneOf(value)}';

/// Validate before publishing a session, not while a widget indexes a phrase.
List<PolyphonicLesson> preparePolyphonicLessons(
        List<PolyphonicLesson> source) =>
    List.unmodifiable(source.map((lesson) {
      if (lesson.character.isEmpty ||
          lesson.readings.isEmpty ||
          lesson.readings.length != lesson.phrases.length ||
          lesson.readings.any((value) =>
              value.trim().isEmpty || PinyinUtils.isCompoundReading(value)) ||
          lesson.phrases.any((value) => value.trim().isEmpty)) {
        throw FormatException('Invalid polyphonic lesson ${lesson.level}');
      }
      return PolyphonicLesson(
          level: lesson.level,
          character: lesson.character,
          readings: List.unmodifiable(lesson.readings),
          phrases: List.unmodifiable(lesson.phrases),
          meanings: List.unmodifiable(lesson.meanings));
    }));

class PolyphonicQuestion {
  PolyphonicQuestion(this.character, Iterable<String> source)
      : readings = List.unmodifiable({
          for (final value in source) polyphonicReadingKey(value): value,
        }.values);
  final String character;
  final List<String> readings;
  Set<String> get readingKeys => readings.map(polyphonicReadingKey).toSet();
}

class PolyphonicPool {
  PolyphonicPool(
      {required Iterable<PolyphonicQuestion> starter,
      required Iterable<PolyphonicQuestion> expanded})
      : starter = List.unmodifiable(starter),
        expanded = List.unmodifiable(expanded);

  factory PolyphonicPool.prepare(
      List<PolyphonicLesson> lessons, List<ChineseEntry> entries,
      {required ScriptDisplay display, required int maxLevel}) {
    final seen = <String>{};
    return PolyphonicPool(
      starter: preparePolyphonicLessons(lessons).map(
          (lesson) => PolyphonicQuestion(lesson.character, lesson.readings)),
      expanded: [
        for (final entry in entries)
          if (entry.isVisibleFor(display: display, maxLevel: maxLevel) &&
              !entry.difficult &&
              !entry.pinyin.any(PinyinUtils.isCompoundReading) &&
              entry.pinyin.map(polyphonicReadingKey).toSet().length > 1 &&
              seen.add(entry.character))
            PolyphonicQuestion(entry.character, entry.pinyin),
      ],
    );
  }

  final List<PolyphonicQuestion> starter;
  final List<PolyphonicQuestion> expanded;

  PolyphonicQuestion? choose(int correctCount, Random random,
      {String? previous}) {
    final pool = correctCount < 10 ? starter : expanded;
    if (pool.isEmpty) return null;
    // Bounded selection also handles duplicate rows for a single character.
    final alternatives =
        pool.where((item) => item.character != previous).toList();
    final candidates = alternatives.isEmpty ? pool : alternatives;
    return candidates[random.nextInt(candidates.length)];
  }
}
