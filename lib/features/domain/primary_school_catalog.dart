import 'dictionary_entry.dart';

class PrimarySchoolBook {
  PrimarySchoolBook(
      {required this.grade,
      required this.semester,
      required Iterable<String> characters})
      : characters = List.unmodifiable(characters);
  final int grade;
  final String semester;
  final List<String> characters;
}

class PrimarySchoolCatalog {
  PrimarySchoolCatalog(Iterable<PrimarySchoolBook> books)
      : books = List.unmodifiable(books);
  final List<PrimarySchoolBook> books;
  PrimarySchoolBook? book(int grade, String semester) {
    for (final item in books) {
      if (item.grade == grade && item.semester == semester) return item;
    }
    return null;
  }
}

abstract interface class PrimarySchoolCatalogRepository {
  Future<PrimarySchoolCatalog> load();
}

class PrimarySchoolLearningData {
  PrimarySchoolLearningData(this.catalog, Iterable<ChineseEntry> entries)
      : entriesByCharacter = Map.unmodifiable({
          for (final entry in entries) entry.character: entry,
        });
  final PrimarySchoolCatalog catalog;
  final Map<String, ChineseEntry> entriesByCharacter;
}
