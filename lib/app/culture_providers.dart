import '../features/domain/poetry_item.dart';
import '../features/domain/culture_content.dart';
import 'package:characters/characters.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/language/pinyin_utils.dart';
import '../core/async/query_cancellation.dart';
import 'repository_providers.dart';

final cultureDetailProvider =
    FutureProvider.autoDispose.family<CultureItem?, String>(
  (ref, id) => ref.watch(cultureRepositoryProvider).getById(id),
);

typedef PoetryIdentity = ({String id, bool fullLibrary});
final poetryDetailProvider =
    FutureProvider.autoDispose.family<PoetryItem?, PoetryIdentity>(
  (ref, identity) async {
    final cancellation = QueryCancellation();
    ref.onDispose(cancellation.cancel);
    final repository = ref.watch(poetryRepositoryProvider);
    final item = await repository.getById(identity.id,
        fullLibrary: identity.fullLibrary);
    cancellation.throwIfCancelled();
    if (item != null || identity.fullLibrary) return item;
    return repository.getById(identity.id, fullLibrary: true);
  },
);

final cultureDisplayModeProvider =
    StateProvider<Set<CultureDisplayMode>>((ref) => <CultureDisplayMode>{});

final cultureItemsProvider =
    FutureProvider.family<List<CultureItem>, CultureCategory>(
  (ref, category) =>
      ref.read(cultureRepositoryProvider).getByCategory(category),
);

final sortedClassicsProvider = FutureProvider<List<CultureItem>>((ref) async {
  final items =
      await ref.watch(cultureItemsProvider(CultureCategory.classics).future);
  final titles = items.map((item) => item.title).toList();
  final readings =
      await ref.read(dictionaryRepositoryProvider).primaryPinyinFor(
            titles.expand((title) => title.characters),
          );
  String key(String title) => title.characters
      .map((character) =>
          PinyinUtils.normalize(readings[character] ?? character))
      .join(' ');
  return [...items]..sort((left, right) {
      final order = key(left.title).compareTo(key(right.title));
      return order != 0 ? order : left.title.compareTo(right.title);
    });
});
