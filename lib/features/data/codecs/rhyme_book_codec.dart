import 'dart:convert';
import '../../domain/rhyme_book.dart';

abstract final class RhymeBookCodec {
  static List<RhymeBook> books(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final ids = <String>{};
    return List.unmodifiable((json['books'] as List).map((row) {
      final book = row as Map<String, dynamic>;
      final id = book['id'] as String;
      if (id.isEmpty || !ids.add(id)) {
        throw const FormatException('Invalid rhyme book identity');
      }
      return RhymeBook(
          id: id,
          title: book['title'] as String,
          summary: book['summary'] as String,
          source: book['source'] as String,
          version: book['version'] as String,
          license: book['license'] as String,
          sections: (book['sections'] as List).map((row) {
            final section = row as Map<String, dynamic>;
            return RhymeSection(
                section['title'] as String,
                section['asset'] as String,
                section['lookup'] as String? ?? '',
                section['group'] as String? ?? '');
          }));
    }));
  }

  static List<RhymeBlock> section(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final result = <RhymeBlock>[];
    // Coalesce storage chunks once. They are not semantic paragraph breaks.
    final entries = <RhymeEntry>[];
    void flush() {
      if (entries.isEmpty) return;
      result.add(RhymeBlock(kind: RhymeBlockKind.entries, entries: entries));
      entries.clear();
    }

    for (final row in json['blocks'] as List) {
      final block = row as Map<String, dynamic>;
      final kind = RhymeBlockKind.values
          .where((kind) => kind.name == block['type'])
          .firstOrNull;
      if (kind == null) {
        throw FormatException('Unknown rhyme block: ${block['type']}');
      }
      if (kind == RhymeBlockKind.entries) {
        for (final row in block['items'] as List) {
          final entry = row as Map<String, dynamic>;
          entries.add(
              RhymeEntry(entry['term'] as String, entry['note'] as String));
        }
      } else {
        flush();
        result.add(RhymeBlock(
            kind: kind,
            text: block['text'] as String,
            term: kind == RhymeBlockKind.gloss ||
                    kind == RhymeBlockKind.definition
                ? block['term'] as String
                : ''));
      }
    }
    flush();
    return List.unmodifiable(result);
  }
}
