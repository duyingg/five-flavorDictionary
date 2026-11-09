import 'poetry_item.dart';
import '../../core/async/query_cancellation.dart';
import 'poetry_query.dart';

/// An indexed result, not an eagerly materialized list of an entire library.
abstract interface class PoetryMatches {
  int get catalogLength;
  int get length;
  PoetryItem itemAt(int index);
}

abstract interface class PoetryBrowseRepository {
  Future<PoetryMatches> search(PoetryQuery query,
      {required bool fullLibrary, required QueryCancellation cancellation});
}
