import 'word_entry.dart';

abstract interface class WordRepository {
  Future<WordEntry?> findExact(String word);
}

abstract interface class WordSearchRepository implements WordRepository {
  Future<List<WordEntry>> searchText(String query, {int limit = 50});
  Future<List<WordEntry>> searchPinyin(List<String> readings, {int limit = 50});
}
