import 'dart:async';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/polyphonic_practice.dart';

enum PolyphonicAnswer { incorrect, duplicate, accepted, complete }

class PolyphonicEndlessRound {
  PolyphonicEndlessRound(
      {required this.question,
      required this.correctCount,
      required this.identity,
      Set<String> guessed = const {},
      this.feedback})
      : guessed = Set.unmodifiable(guessed);
  final PolyphonicQuestion? question;
  final int correctCount;
  final int identity;
  final Set<String> guessed;
  final PolyphonicAnswer? feedback;
  bool get advancing => feedback == PolyphonicAnswer.complete;
}

class PolyphonicEndlessController
    extends StateNotifier<AsyncValue<PolyphonicEndlessRound>> {
  PolyphonicEndlessController(
      {required this.loadPool,
      required int completed,
      required this.onProgress,
      Random? random,
      this.feedbackDuration = const Duration(milliseconds: 450)})
      : _completed = completed,
        _random = random ?? Random(),
        super(const AsyncLoading());
  final Future<PolyphonicPool> Function() loadPool;
  final void Function(int) onProgress;
  final Duration feedbackDuration;
  final Random _random;
  int _completed;
  int _generation = 0;
  int _identity = 0;
  Timer? _advance;
  PolyphonicPool? _pool;
  AsyncValue<PolyphonicEndlessRound> get snapshot => state;

  Future<void> load() async {
    final generation = ++_generation;
    ++_identity;
    _advance?.cancel();
    state = const AsyncLoading();
    try {
      final pool = await loadPool();
      if (!mounted || generation != _generation) return;
      _pool = pool;
      _next();
    } on Object catch (error, stack) {
      if (mounted && generation == _generation) {
        state = AsyncError(error, stack);
      }
    }
  }

  void _next({String? previous}) {
    state = AsyncData(PolyphonicEndlessRound(
        question: _pool!.choose(_completed, _random, previous: previous),
        correctCount: _completed,
        identity: ++_identity));
  }

  void answer(int identity, String? reading) {
    if (!mounted) return;
    final round = state.valueOrNull;
    final question = round?.question;
    if (round == null ||
        question == null ||
        round.identity != identity ||
        round.advancing) {
      return;
    }
    final key = reading == null ? null : polyphonicReadingKey(reading);
    final guessed = {...round.guessed};
    final required = question.readingKeys;
    final PolyphonicAnswer feedback;
    if (key == null || !required.contains(key)) {
      feedback = PolyphonicAnswer.incorrect;
    } else if (!guessed.add(key)) {
      feedback = PolyphonicAnswer.duplicate;
    } else {
      feedback = guessed.length == required.length
          ? PolyphonicAnswer.complete
          : PolyphonicAnswer.accepted;
    }
    if (feedback == PolyphonicAnswer.complete) ++_completed;
    state = AsyncData(PolyphonicEndlessRound(
        question: question,
        correctCount: _completed,
        identity: identity,
        guessed: guessed,
        feedback: feedback));
    if (feedback != PolyphonicAnswer.complete) return;
    // Credit the accepted answer now, independently of the visual delay.
    onProgress(_completed);
    _advance = Timer(feedbackDuration, () {
      if (!mounted || state.valueOrNull?.identity != identity) return;
      _next(previous: question.character);
    });
  }

  @override
  void dispose() {
    ++_generation;
    _advance?.cancel();
    super.dispose();
  }
}
