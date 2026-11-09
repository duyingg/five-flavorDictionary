import 'dictionary_entry.dart';

abstract interface class DictionaryRepository {
  Future<ChineseEntry?> findExactCharacter(String character);
  Future<Map<String, String>> primaryPinyinFor(Iterable<String> characters);
  Future<List<ChineseEntry>> all();
}
