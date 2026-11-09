class RhymeSection {
  const RhymeSection(this.title, this.asset, this.lookup, this.group);
  final String title, asset, lookup, group;
}

class RhymeBook {
  RhymeBook(
      {required this.id,
      required this.title,
      required this.summary,
      required this.source,
      required this.version,
      required this.license,
      required Iterable<RhymeSection> sections})
      : sections = List.unmodifiable(sections);
  final String id, title, summary, source, version, license;
  final List<RhymeSection> sections;
}

enum RhymeBlockKind {
  entries,
  heading,
  editorNote,
  body,
  gloss,
  definition,
  note
}

class RhymeEntry {
  const RhymeEntry(this.term, this.note);
  final String term, note;
}

class RhymeBlock {
  RhymeBlock(
      {required this.kind,
      this.term = '',
      this.text = '',
      Iterable<RhymeEntry> entries = const []})
      : entries = List.unmodifiable(entries);
  final RhymeBlockKind kind;
  final String term, text;
  final List<RhymeEntry> entries;
}

abstract interface class RhymeBookRepository {
  Future<List<RhymeBook>> books();
  Future<List<RhymeBlock>> section(String asset);
}
