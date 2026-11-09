import 'package:wuwei_dictionary/features/domain/word_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/features/domain/word_repository.dart';
import 'package:wuwei_dictionary/features/learning/application/word_search.dart';

class _Words implements WordSearchRepository {
  int count = 50;
  bool fail = false;
  final limits = <int>[];
  @override
  Future<WordEntry?> findExact(String word) async => null;
  @override
  Future<List<WordEntry>> searchText(String query, {int limit = 50}) async {
    limits.add(limit);
    if (fail) throw StateError('storage unavailable');
    return List.generate(
        count < limit ? count : limit,
        (index) =>
            WordEntry(word: '$query$index', pinyin: 'zi', definition: '释义'));
  }

  @override
  Future<List<WordEntry>> searchPinyin(List<String> readings,
          {int limit = 50}) =>
      searchText(readings.join(' '), limit: limit);
}

void main() {
  test('exactly fifty matches has no phantom extra page', () async {
    final words = _Words();
    final controller = WordSearchController(WordSearch(words));
    addTearDown(controller.dispose);
    await controller.search(WordQuery.text('天地'));
    expect(controller.snapshot.data!.items, hasLength(50));
    expect(controller.snapshot.data!.hasMore, isFalse);
    await controller.loadMore();
    expect(words.limits, [51]);
  });

  test(
      'failed pagination preserves displayed items and retries without skipping',
      () async {
    final words = _Words()..count = 120;
    final controller = WordSearchController(WordSearch(words));
    addTearDown(controller.dispose);
    await controller.search(WordQuery.text('天地'));
    words.fail = true;
    await controller.loadMore();
    expect(controller.snapshot.data!.items, hasLength(50));
    expect(controller.snapshot.error, isNotNull);
    words.fail = false;
    await controller.loadMore();
    expect(controller.snapshot.data!.items, hasLength(100));
    await controller.loadMore();
    expect(controller.snapshot.data!.items, hasLength(120));
    expect(controller.snapshot.data!.hasMore, isFalse);
    expect(words.limits, [51, 101, 101, 151]);
    await controller.search(WordQuery.pinyin(['tian', 'di']));
    expect(controller.snapshot.data!.items, hasLength(50));
  });

  test('query validation and pinyin snapshot belong to the use case boundary',
      () {
    expect(() => WordQuery.text('甲'), throwsFormatException);
    expect(() => WordQuery.text('甲abc'), throwsFormatException);
    expect(() => WordQuery.pinyin(['invalid']), throwsFormatException);
    final readings = ['tian', 'di'];
    final query = WordQuery.pinyin(readings);
    readings.clear();
    expect(query.readings, ['tian', 'di']);
    expect(WordQuery.text('  天地  ').text, '天地');
  });
}
