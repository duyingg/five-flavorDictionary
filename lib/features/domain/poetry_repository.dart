import 'poetry_item.dart';
import 'poetry_query.dart';

/// A lazy result, independent of binary records and their physical indexes.
abstract interface class PoetryItems {
  int get length;
  PoetryItem itemAt(int position);
}

abstract interface class PoetryLibrary {
  int get length;
  PoetryItem? findById(String id);
  PoetryItems select(PoetryQuery query);
  Future<PoetryItems?> selectAsync(PoetryQuery query,
      {int chunkSize = 4096, bool Function()? isCancelled});
}

abstract interface class PoetryRepository {
  Future<PoetryLibrary> catalog({bool fullLibrary = false});
  Future<PoetryItem?> getById(String id, {bool fullLibrary = false});
}
