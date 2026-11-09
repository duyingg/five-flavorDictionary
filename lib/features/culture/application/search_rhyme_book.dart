import '../../../core/async/query_cancellation.dart';
import '../../domain/rhyme_book.dart';

/// Search only normalized copies. The displayed glyphs/notes stay verbatim.
class SearchRhymeBook {
  const SearchRhymeBook(this.normalize);
  final String Function(String) normalize;

  Future<List<int>> contents(
      RhymeBook book, String query, QueryCancellation cancellation) async {
    final needle = normalize(query.trim());
    final result = <int>[];
    for (var index = 0; index < book.sections.length; index++) {
      cancellation.throwIfCancelled();
      final section = book.sections[index];
      if (needle.isEmpty ||
          normalize('${section.group}\n${section.title}\n${section.lookup}')
              .contains(needle)) {
        result.add(index);
      }
      if (index % 256 == 255) await Future<void>.delayed(Duration.zero);
    }
    cancellation.throwIfCancelled();
    return List.unmodifiable(result);
  }

  Future<List<RhymeBlock>> section(List<RhymeBlock> source, String query,
      QueryCancellation cancellation) async {
    cancellation.throwIfCancelled();
    final needle = normalize(query.trim());
    if (needle.isEmpty) return source;
    final result = <RhymeBlock>[];
    RhymeBlock? heading;
    var work = 0;
    for (final block in source) {
      cancellation.throwIfCancelled();
      if (++work % 256 == 0) await Future<void>.delayed(Duration.zero);
      if (block.kind == RhymeBlockKind.heading) {
        heading = block;
        continue;
      }
      RhymeBlock? match;
      if (block.kind == RhymeBlockKind.entries) {
        final entries = <RhymeEntry>[];
        for (final entry in block.entries) {
          cancellation.throwIfCancelled();
          if (++work % 256 == 0) await Future<void>.delayed(Duration.zero);
          if (normalize('${entry.term} ${entry.note}').contains(needle)) {
            entries.add(entry);
          }
        }
        if (entries.isNotEmpty) {
          match = RhymeBlock(kind: RhymeBlockKind.entries, entries: entries);
        }
      } else if (normalize('${block.term} ${block.text}').contains(needle)) {
        match = block;
      }
      if (match == null) continue;
      if (heading != null) {
        result.add(heading);
        heading = null;
      }
      result.add(match);
    }
    cancellation.throwIfCancelled();
    return List.unmodifiable(result);
  }
}
