import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/core/async/query_cancellation.dart';
import 'package:wuwei_dictionary/features/data/poetry_browse_repository.dart';
import 'package:wuwei_dictionary/features/data/poetry_repository.dart';
import 'package:wuwei_dictionary/features/domain/poetry_query.dart';

void main() {
  test('author browsing uses exact attribution in the shipped indexed corpus',
      () async {
    final repository = IndexedPoetryBrowseRepository(AssetPoetryRepository());
    final matches = await repository.search(
        const PoetryQuery(
            author: '李白',
            exactAuthor: true,
            dynasty: '唐',
            order: PoetryOrder.ascending),
        fullLibrary: false,
        cancellation: QueryCancellation());
    expect(matches.length, greaterThan(0));
    for (var i = 0; i < matches.length; i++) {
      expect(matches.itemAt(i).author, '李白');
      expect(matches.itemAt(i).dynasty, '唐');
    }
    final substring = await repository.search(const PoetryQuery(author: '李'),
        fullLibrary: false, cancellation: QueryCancellation());
    final exact = await repository.search(
        const PoetryQuery(author: '李', exactAuthor: true),
        fullLibrary: false,
        cancellation: QueryCancellation());
    expect(exact.length, lessThan(substring.length));
    for (var i = 0; i < exact.length; i++) {
      expect(exact.itemAt(i).author, '李');
    }
  });
}
