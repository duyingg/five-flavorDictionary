import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/polyphonic_lesson.dart';
import '../../domain/polyphonic_lesson_repository.dart';
import '../../domain/polyphonic_practice.dart';

class PolyphonicChallengeRound {
  const PolyphonicChallengeRound(
      {required this.lessons,
      required this.level,
      required this.reading,
      required this.identity,
      this.correct});
  final List<PolyphonicLesson> lessons;
  final int level;
  final int reading;
  final int identity;
  final bool? correct;
  bool get complete => level >= lessons.length;
  PolyphonicLesson? get lesson => complete ? null : lessons[level];
  bool get lastReading => reading + 1 == lesson?.readings.length;
  List<String> get guessed => lesson == null
      ? const []
      : lesson!.readings.take(reading + (correct == true ? 1 : 0)).toList();
}

class PolyphonicChallengeController
    extends StateNotifier<AsyncValue<PolyphonicChallengeRound>> {
  PolyphonicChallengeController(this.repository,
      {required int completed, required this.onProgress})
      : _completed = completed,
        super(const AsyncLoading());
  final PolyphonicLessonRepository repository;
  final void Function(int) onProgress;
  int _completed;
  int _generation = 0;
  int _identity = 0;
  AsyncValue<PolyphonicChallengeRound> get snapshot => state;

  Future<void> load() async {
    final generation = ++_generation;
    ++_identity;
    state = const AsyncLoading();
    try {
      final lessons = preparePolyphonicLessons(await repository.all());
      if (!mounted || generation != _generation) return;
      state = AsyncData(PolyphonicChallengeRound(
          lessons: lessons,
          level: _completed.clamp(0, lessons.length),
          reading: 0,
          identity: _identity));
    } on Object catch (error, stack) {
      if (mounted && generation == _generation) {
        state = AsyncError(error, stack);
      }
    }
  }

  /// Returns an immutable acknowledgement for the UI dialog. A repeated or
  /// stale answer cannot open another dialog or advance a different question.
  PolyphonicChallengeRound? answer(int identity, String? reading) {
    if (!mounted) return null;
    final round = state.valueOrNull;
    if (round == null ||
        round.complete ||
        round.identity != identity ||
        round.correct == true) {
      return null;
    }
    final correct = reading != null &&
        polyphonicReadingKey(reading) ==
            polyphonicReadingKey(round.lesson!.readings[round.reading]);
    final next = PolyphonicChallengeRound(
        lessons: round.lessons,
        level: round.level,
        reading: round.reading,
        identity: identity,
        correct: correct);
    state = AsyncData(next);
    return correct ? next : null;
  }

  void acknowledge(int identity) {
    if (!mounted) return;
    final round = state.valueOrNull;
    if (round == null || round.identity != identity || round.correct != true) {
      return;
    }
    final nextLevel = round.lastReading ? round.level + 1 : round.level;
    state = AsyncData(PolyphonicChallengeRound(
        lessons: round.lessons,
        level: nextLevel,
        reading: round.lastReading ? 0 : round.reading + 1,
        identity: ++_identity));
    if (round.lastReading) {
      _completed = nextLevel;
      onProgress(nextLevel);
    }
  }
}
