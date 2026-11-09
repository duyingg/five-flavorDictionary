import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/domain/polyphonic_practice.dart';
import '../features/learning/application/polyphonic_challenge.dart';
import '../features/learning/application/polyphonic_endless.dart';
import 'repository_providers.dart';
import 'user_state_providers.dart';

// Existing progress is process-local. Route disposal releases the active
// question; it does not erase completed lessons/answers in this process.
final polyphonicChallengeLevelProvider = StateProvider<int>((ref) => 0);
final polyphonicEndlessCorrectProvider = StateProvider<int>((ref) => 0);

final polyphonicChallengeProvider = StateNotifierProvider.autoDispose.family<
        PolyphonicChallengeController,
        AsyncValue<PolyphonicChallengeRound>,
        Object>(
    (ref, session) => PolyphonicChallengeController(
        ref.watch(polyphonicLearningRepositoryProvider),
        completed: ref.read(polyphonicChallengeLevelProvider),
        onProgress: (value) =>
            ref.read(polyphonicChallengeLevelProvider.notifier).state = value)
      ..load());

final polyphonicEndlessProvider = StateNotifierProvider.autoDispose.family<
    PolyphonicEndlessController,
    AsyncValue<PolyphonicEndlessRound>,
    Object>((ref, session) {
  final lessons = ref.watch(polyphonicLearningRepositoryProvider);
  final dictionary = ref.watch(dictionaryRepositoryProvider);
  return PolyphonicEndlessController(
      completed: ref.read(polyphonicEndlessCorrectProvider),
      onProgress: (value) =>
          ref.read(polyphonicEndlessCorrectProvider.notifier).state = value,
      loadPool: () async {
        final settingsFuture = ref.read(settingsControllerProvider.future);
        final (settings, source, entries) =
            await (settingsFuture, lessons.all(), dictionary.all()).wait;
        return PolyphonicPool.prepare(source, entries,
            display: settings.scriptDisplay,
            maxLevel: settings.maxCharacterLevel);
      })
    ..load();
});
