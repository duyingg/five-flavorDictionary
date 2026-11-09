import '../features/domain/script.dart';
import 'package:characters/characters.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'repository_providers.dart';
import 'user_state_providers.dart';
import 'storage_providers.dart';
import '../features/learning/application/guess_game.dart';

final guessGameProvider = StateNotifierProvider.autoDispose
    .family<GuessGameController, AsyncValue<GuessRound>, Object>(
        (ref, session) {
  final controller = GuessGameController(
      ref.watch(dictionaryRepositoryProvider),
      ref.watch(guessProgressRepositoryProvider));
  ref.listen(
      settingsControllerProvider.select((value) => (
            display:
                value.valueOrNull?.scriptDisplay ?? ScriptDisplay.simplified,
            maxLevel: value.valueOrNull?.maxCharacterLevel ?? 3,
          )),
      (_, criteria) => controller.load(criteria),
      fireImmediately: true);
  return controller;
});

final primaryPinyinProvider =
    FutureProvider.autoDispose.family<Map<String, String>, String>(
  (ref, text) =>
      ref.read(dictionaryRepositoryProvider).primaryPinyinFor(text.characters),
);
final contextualPinyinProvider =
    FutureProvider.autoDispose.family<List<String>, String>(
  (ref, text) => ref.read(contextualPinyinRepositoryProvider).resolve(
        text,
        ref.read(dictionaryRepositoryProvider),
      ),
);
