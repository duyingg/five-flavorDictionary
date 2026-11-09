class ClassicalExample {
  const ClassicalExample(
      {required this.bookId,
      required this.title,
      required this.heading,
      required this.original,
      required this.translation});
  final String bookId;
  final String title;
  final String heading;
  final String original;
  final String translation;
}

class ClassicalSearchResult {
  ClassicalSearchResult(
      {required this.bookCount, required List<ClassicalExample> matches})
      : matches = List.unmodifiable(matches);
  final int bookCount;
  final List<ClassicalExample> matches;
}

abstract interface class ClassicalLookupRepository {
  Future<ClassicalSearchResult> search(String query);
}
