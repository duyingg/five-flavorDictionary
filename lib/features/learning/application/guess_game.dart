import '../../domain/script.dart';
import '../../domain/dictionary_entry.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/language/pinyin_utils.dart';
import '../../domain/character_visibility.dart';
import '../../domain/dictionary_repository.dart';
import '../../domain/guess_progress_repository.dart';

typedef GuessCriteria = ({ScriptDisplay display, int maxLevel});

class GuessSaveFailure {
  const GuessSaveFailure(this.character, this.error);
  final String character;
  final Object error;
}

class GuessRound {
  GuessRound(
      {required List<ChineseEntry> pool,
      required Set<String> guessed,
      this.current,
      this.correct,
      this.saving = false,
      this.failure})
      : pool = List.unmodifiable(pool),
        guessed = Set.unmodifiable(guessed);
  const GuessRound._(this.pool, this.guessed, this.current, this.correct,
      this.saving, this.failure);
  final List<ChineseEntry> pool;
  final Set<String> guessed;
  final ChineseEntry? current;
  final bool? correct;
  final bool saving;
  final GuessSaveFailure? failure;

  GuessRound copyWith(
          {Set<String>? guessed,
          ChineseEntry? current,
          bool clearCurrent = false,
          bool? correct,
          bool clearFeedback = false,
          bool? saving,
          GuessSaveFailure? failure,
          bool clearFailure = false}) =>
      GuessRound._(
          pool,
          guessed == null ? this.guessed : Set.unmodifiable(guessed),
          clearCurrent ? null : current ?? this.current,
          clearFeedback ? null : correct ?? this.correct,
          saving ?? this.saving,
          clearFailure ? null : failure ?? this.failure);
}

/// Owns the question identity, answer commit and delayed advance. A widget
/// cannot accidentally persist whatever question happens to be visible later.
class GuessGameController extends StateNotifier<AsyncValue<GuessRound>> {
  GuessGameController(this.dictionary, this.progress,
      {Random? random,
      this.feedbackDuration = const Duration(milliseconds: 550)})
      : _random = random ?? Random(),
        super(const AsyncLoading());
  final DictionaryRepository dictionary;
  final GuessProgressRepository progress;
  final Duration feedbackDuration;
  final Random _random;
  int _loadGeneration = 0;
  int _roundIdentity = 0;
  Timer? _advance;
  Future<void>? _pendingSave;
  GuessSaveFailure? _saveFailure;
  GuessCriteria? _criteria;
  AsyncValue<GuessRound> get snapshot => state;

  Future<void> load(GuessCriteria criteria) async {
    _criteria = criteria;
    final generation = ++_loadGeneration;
    ++_roundIdentity;
    _advance?.cancel();
    state = const AsyncLoading();
    try {
      final (entries, guessed) = await (
        dictionary.all(),
        () async {
          await _pendingSave;
          return progress.load();
        }()
      ).wait;
      if (!mounted || generation != _loadGeneration) return;
      final seen = <String>{};
      final pool = [
        for (final entry in entries)
          if (entry.isVisibleFor(
                  display: criteria.display,
                  maxLevel: criteria.maxLevel.clamp(1, 2)) &&
              entry.pinyin.isNotEmpty &&
              !entry.pinyin.any(PinyinUtils.isCompoundReading) &&
              seen.add(entry.character))
            entry
      ];
      state = AsyncData(GuessRound(
          pool: pool,
          guessed: guessed,
          current: _choose(pool, guessed),
          failure: _saveFailure));
    } on Object catch (error, stack) {
      if (mounted && generation == _loadGeneration) {
        state = AsyncError(error, stack);
      }
    }
  }

  Future<void> retryLoad() => load(_criteria!);

  ChineseEntry? _choose(List<ChineseEntry> pool, Set<String> guessed,
      [String? previous]) {
    final remaining =
        pool.where((entry) => !guessed.contains(entry.character)).toList();
    if (remaining.length > 1) {
      remaining.removeWhere((entry) => entry.character == previous);
    }
    return remaining.isEmpty
        ? null
        : remaining[_random.nextInt(remaining.length)];
  }

  void skip() {
    final round = state.valueOrNull;
    if (round == null || round.saving || round.failure != null) return;
    ++_roundIdentity;
    _advance?.cancel();
    final next = _choose(round.pool, round.guessed, round.current?.character);
    state = AsyncData(round.copyWith(
        current: next, clearCurrent: next == null, clearFeedback: true));
  }

  Future<void> answer(String? reading) {
    final round = state.valueOrNull;
    final entry = round?.current;
    if (round == null ||
        entry == null ||
        round.saving ||
        _saveFailure != null ||
        round.correct == true) {
      return Future.value();
    }
    if (reading == null || !entry.pinyin.contains(reading)) {
      state = AsyncData(round.copyWith(correct: false));
      return Future.value();
    }
    state = AsyncData(round.copyWith(correct: true, saving: true));
    return _startSave(entry.character, _roundIdentity);
  }

  Future<void> retrySave() {
    final failure = _saveFailure;
    if (failure == null || _pendingSave != null) return Future.value();
    final round = state.valueOrNull;
    if (round == null) return Future.value();
    state = AsyncData(round.copyWith(saving: true));
    return _startSave(failure.character,
        round.current?.character == failure.character ? _roundIdentity : -1);
  }

  Future<void> _startSave(String character, int roundIdentity) {
    final operation = _save(character, roundIdentity);
    _pendingSave = operation;
    return operation.whenComplete(() {
      if (identical(_pendingSave, operation)) _pendingSave = null;
    });
  }

  Future<void> _save(String character, int roundIdentity) async {
    try {
      final guessed = await progress.markGuessed(character);
      _saveFailure = null;
      if (!mounted) return;
      final round = state.valueOrNull;
      if (round != null) {
        state = AsyncData(round.copyWith(
            guessed: guessed, saving: false, clearFailure: true));
        if (roundIdentity == _roundIdentity) {
          _advance?.cancel();
          _advance = Timer(feedbackDuration, () {
            if (mounted && roundIdentity == _roundIdentity) skip();
          });
        }
      }
    } on Object catch (error) {
      _saveFailure = GuessSaveFailure(character, error);
      if (!mounted) return;
      final round = state.valueOrNull;
      if (round != null) {
        state = AsyncData(round.copyWith(saving: false, failure: _saveFailure));
      }
    }
  }

  @override
  void dispose() {
    ++_loadGeneration;
    ++_roundIdentity;
    _advance?.cancel();
    super.dispose();
  }
}
