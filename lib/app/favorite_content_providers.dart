import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../features/domain/poetry_item.dart';
import 'repository_providers.dart';

/// Favorites may refer to either library regardless of the current selector.
/// Cache by identity while visible; presentation rebuilds do not repeat lookup.
final favoritePoemProvider =
    FutureProvider.autoDispose.family<PoetryItem?, String>((ref, id) async {
  final repository = ref.watch(poetryRepositoryProvider);
  return await repository.getById(id) ??
      await repository.getById(id, fullLibrary: true);
});
