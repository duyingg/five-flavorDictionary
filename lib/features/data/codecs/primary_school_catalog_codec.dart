import 'dart:convert';
import 'package:characters/characters.dart';
import '../../domain/primary_school_catalog.dart';

abstract final class PrimarySchoolCatalogCodec {
  static PrimarySchoolCatalog decode(String source) {
    final raw = jsonDecode(source) as Map<String, dynamic>;
    final seen = <(int, String)>{};
    return PrimarySchoolCatalog((raw['books'] as List).map((row) {
      final book = row as Map<String, dynamic>;
      final grade = book['grade'] as int;
      final semester = book['semester'] as String;
      if (grade < 1 ||
          grade > 6 ||
          !const ['上', '下'].contains(semester) ||
          !seen.add((grade, semester))) {
        throw const FormatException('Invalid or duplicate primary school book');
      }
      return PrimarySchoolBook(
          grade: grade,
          semester: semester,
          characters: (book['characters'] as String).characters);
    }));
  }
}
