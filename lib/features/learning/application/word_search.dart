import '../../domain/word_entry.dart';
import 'package:characters/characters.dart';

import '../../../core/async/query_controller.dart';
import '../../../core/language/pinyin_utils.dart';
import '../../dictionary/single_han_validator.dart';
import '../../domain/word_repository.dart';

class WordQuery {
  WordQuery.text(String input)
      : text = input.trim(),
        readings = const [] {
    final characters = text!.characters.toList(growable: false);
    if (characters.length < 2 ||
        characters.length > 16 ||
        characters.any((value) =>
            const SingleHanValidator().validate(value) is! ValidHan)) {
      throw const FormatException('请输入 2—16 个连续汉字');
    }
  }
  WordQuery.pinyin(Iterable<String> values)
      : text = null,
        readings = List.unmodifiable(values) {
    if (readings.isEmpty ||
        readings.any((value) => !PinyinUtils.isValidSyllable(value))) {
      throw const FormatException('请先添加有效的逐字拼音');
    }
  }
  final String? text;
  final List<String> readings;
}

class WordSearchRequest {
  const WordSearchRequest(this.query, {this.limit = 50});
  final WordQuery query;
  final int limit;
}

class WordSearchResult {
  WordSearchResult(Iterable<WordEntry> items, {required this.hasMore})
      : items = List.unmodifiable(items);
  final List<WordEntry> items;
  final bool hasMore;
}

class WordSearch {
  const WordSearch(this.repository);
  final WordSearchRepository repository;
  Future<WordSearchResult> call(
      WordSearchRequest request, QueryCancellation cancellation) async {
    cancellation.throwIfCancelled();
    if (request.limit < 1) throw ArgumentError.value(request.limit, 'limit');
    final query = request.query;
    // Look ahead by one, avoiding the old extra "load more" request when a
    // result happens to contain exactly a multiple of fifty records.
    final matches = query.text != null
        ? await repository.searchText(query.text!, limit: request.limit + 1)
        : await repository.searchPinyin(query.readings,
            limit: request.limit + 1);
    cancellation.throwIfCancelled();
    return WordSearchResult(matches.take(request.limit),
        hasMore: matches.length > request.limit);
  }
}

class WordSearchController
    extends QueryController<WordSearchRequest, WordSearchResult> {
  WordSearchController(WordSearch search) : super(search.call);
  Future<void> search(WordQuery query) => run(WordSearchRequest(query));
  Future<void> loadMore() {
    final data = state.data;
    if (state.isLoading || data == null || !data.hasMore) return Future.value();
    if (state.error != null) return retry();
    return run(
        WordSearchRequest(state.query!.query, limit: data.items.length + 50),
        retainData: true);
  }
}
