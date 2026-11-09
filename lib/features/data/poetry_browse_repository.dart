import '../domain/poetry_repository.dart';
import '../domain/poetry_item.dart';
import '../../core/async/query_cancellation.dart';
import '../domain/poetry_browse_repository.dart';
import '../domain/poetry_query.dart';

class IndexedPoetryBrowseRepository implements PoetryBrowseRepository {
  const IndexedPoetryBrowseRepository(this.repository);
  final PoetryRepository repository;
  @override
  Future<PoetryMatches> search(PoetryQuery query,
      {required bool fullLibrary,
      required QueryCancellation cancellation}) async {
    final catalog = await repository.catalog(fullLibrary: fullLibrary);
    cancellation.throwIfCancelled();
    final selection = await catalog.selectAsync(query,
        isCancelled: () => cancellation.isCancelled);
    cancellation.throwIfCancelled();
    if (selection == null) throw const QueryCancelled();
    return _IndexedMatches(catalog.length, selection);
  }
}

class _IndexedMatches implements PoetryMatches {
  const _IndexedMatches(this.catalogLength, this.selection);
  @override
  final int catalogLength;
  final PoetryItems selection;
  @override
  int get length => selection.length;
  @override
  PoetryItem itemAt(int index) => selection.itemAt(index);
}
