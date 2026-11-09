import 'poetry_vocabulary.dart';

abstract interface class PoetryVocabularyRepository {
  Future<PoetryVocabulary> loadVocabulary();
  Future<PoetryVocabularySelections> loadSelections();
}
