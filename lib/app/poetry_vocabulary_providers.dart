import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/data/poetry_vocabulary_repository.dart';
import '../features/domain/poetry_vocabulary.dart';
import '../features/domain/poetry_vocabulary_repository.dart';
import 'repository_providers.dart';

final poetryVocabularyRepositoryProvider = Provider<PoetryVocabularyRepository>(
    (ref) => AssetPoetryVocabularyRepository());
final poetryVocabularyProvider = FutureProvider<PoetryVocabulary>(
    (ref) => ref.watch(poetryVocabularyRepositoryProvider).loadVocabulary());
final poetryVocabularySelectionsProvider =
    FutureProvider<PoetryVocabularySelections>((ref) =>
        ref.watch(poetryVocabularyRepositoryProvider).loadSelections());

// Search depends on the query, library and converter, not display settings.
final poetryVocabularySearchProvider = Provider.autoDispose
    .family<AsyncValue<List<PoetryVocabularyEntry>>, String>((ref, query) {
  final library = ref.watch(poetryVocabularyProvider);
  final converter = ref.watch(hanScriptConverterProvider);
  return library.when(
      data: (vocabulary) =>
          converter.whenData((converter) => vocabulary.search({
                query,
                converter.toTraditional(query),
                converter.toSimplified(query),
              })),
      loading: () => const AsyncLoading(),
      error: (error, stack) => AsyncError(error, stack));
});
