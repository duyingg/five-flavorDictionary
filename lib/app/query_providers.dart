import '../features/domain/script.dart';
import '../features/domain/dictionary_entry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/async/query_controller.dart';
import '../features/learning/application/classical_search.dart';
import '../features/learning/application/word_search.dart';
import '../features/domain/word_repository.dart';
import '../core/language/pinyin_utils.dart';
import '../features/index_search/index_catalog.dart';
import '../features/culture/application/poetry_browse.dart';
import '../features/data/poetry_browse_repository.dart';
import '../features/dictionary/application/dictionary_lookup.dart';
import 'repository_providers.dart';
import 'user_state_providers.dart';

final dictionaryLookupProvider = Provider((ref) => DictionaryLookup(
    ref.watch(dictionaryRepositoryProvider),
    ref.watch(wordRepositoryProvider)));

final characterLookupProvider =
    FutureProvider.autoDispose.family<ChineseEntry?, String>((ref, value) {
  final cancellation = QueryCancellation();
  ref.onDispose(cancellation.cancel);
  return ref.watch(dictionaryLookupProvider).character(value, cancellation);
});

final wordLookupProvider =
    FutureProvider.autoDispose.family<WordLookup?, String>((ref, value) {
  final cancellation = QueryCancellation();
  ref.onDispose(cancellation.cancel);
  return ref.watch(dictionaryLookupProvider).word(value, cancellation);
});

final textLookupProvider =
    FutureProvider.autoDispose.family<WordLookup?, String>((ref, value) {
  final cancellation = QueryCancellation();
  ref.onDispose(cancellation.cancel);
  return ref.watch(dictionaryLookupProvider).text(value, cancellation);
});

/// Recording a viewed lookup is independent from loading it. Storage errors
/// must not turn a successful dictionary lookup into an absent entry.
final lookupHistoryProvider = FutureProvider.autoDispose.family<void, String>(
    (ref, value) =>
        ref.read(searchHistoryControllerProvider.notifier).add(value));

final poetryBrowseProvider = StateNotifierProvider.autoDispose.family<
    PoetryBrowseController,
    QueryState<PoetryBrowseRequest, PoetryBrowsePage>,
    PoetryBrowseSession>(
  (ref, session) {
    final repository =
        IndexedPoetryBrowseRepository(ref.watch(poetryRepositoryProvider));
    final controller = PoetryBrowseController(BrowsePoetry(repository, () {
      if (ref.read(hanScriptConverterProvider).hasError) {
        ref.invalidate(hanScriptConverterProvider);
      }
      return ref.read(hanScriptConverterProvider.future);
    }));
    ref.listen(
        settingsControllerProvider.select((value) => (
              full: value.valueOrNull?.fullPoetryLibrary ?? false,
              display:
                  value.valueOrNull?.scriptDisplay ?? ScriptDisplay.simplified,
            )),
        (_, settings) => controller.browse(PoetryBrowseRequest(
            query: controller.snapshot.query?.query ?? session.initialQuery,
            pageSize: session.pageSize,
            fullLibrary: settings.full,
            display: settings.display)),
        fireImmediately: true);
    return controller;
  },
);

final wordSearchProvider = StateNotifierProvider.autoDispose.family<
    WordSearchController,
    QueryState<WordSearchRequest, WordSearchResult>,
    Object>(
  (ref, session) {
    final repository = ref.watch(wordRepositoryProvider);
    if (repository is! WordSearchRepository) {
      throw UnsupportedError('当前词库不支持词语检索');
    }
    return WordSearchController(WordSearch(repository));
  },
);

final wordPinyinOptionsProvider =
    FutureProvider.autoDispose<List<String>>((ref) async {
  final entries = await ref.watch(dictionaryRepositoryProvider).all();
  final readings = <String>{
    for (final entry in entries)
      for (final reading in entry.pinyin)
        if (PinyinUtils.isValidSyllable(reading))
          PinyinUtils.normalize(reading),
  }.toList()
    ..sort();
  return List.unmodifiable(readings);
});

final classicalSearchProvider = StateNotifierProvider.autoDispose.family<
    QueryController<String, ClassicalLookup>,
    QueryState<String, ClassicalLookup>,
    Object>(
  (ref, session) => QueryController(ClassicalSearch(
          ref.watch(classicalLookupRepositoryProvider),
          ref.watch(dictionaryRepositoryProvider),
          ref.watch(wordRepositoryProvider))
      .call),
);

typedef IndexCriteria = ({ScriptDisplay script, int maxLevel});

/// Retain the displayed catalog during a replacement, preserving the scroll
/// widget's identity. Request identity still prevents stale results publishing.
final indexCatalogProvider = StateNotifierProvider.autoDispose.family<
    QueryController<IndexCriteria, IndexCatalog>,
    QueryState<IndexCriteria, IndexCatalog>,
    Object>(
  (ref, session) {
    final repository = ref.watch(dictionaryRepositoryProvider);
    final controller = QueryController<IndexCriteria, IndexCatalog>(
        (criteria, cancellation) async {
      final source = await repository.all();
      cancellation.throwIfCancelled();
      return IndexCatalog(source,
          display: criteria.script, maxLevel: criteria.maxLevel);
    });
    ref.listen(
        settingsControllerProvider.select((value) => (
              script:
                  value.valueOrNull?.scriptDisplay ?? ScriptDisplay.simplified,
              maxLevel: value.valueOrNull?.maxCharacterLevel ?? 3,
            )),
        (_, criteria) => controller.run(criteria, retainData: true),
        fireImmediately: true);
    return controller;
  },
);
