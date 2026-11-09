import '../domain/culture_content.dart';

int readingOffsetWithoutIndent(String text, int offset) => text
    .substring(0, offset)
    .replaceAll(RegExp(r'^[ \t\u3000]+', multiLine: true), '')
    .length;

class ReadingNotePlacement {
  const ReadingNotePlacement(this.source, this.annotation);
  final int source;
  final CultureAnnotation annotation;
}

/// Fallback for old poems/articles without explicit passage-level bindings.
/// Reserve longer words first, then assign each note to an independent match.
List<ReadingNotePlacement> layoutLegacyReadingNotes(
    List<String> sources, List<({String text, String term})> notes) {
  final candidates = <({int source, int note, int start, int end})>[];
  for (var source = 0; source < sources.length; source++) {
    for (var note = 0; note < notes.length; note++) {
      final term = notes[note].term;
      if (term.isEmpty) continue;
      var from = 0;
      while (from < sources[source].length) {
        final start = sources[source].indexOf(term, from);
        if (start < 0) break;
        candidates.add((
          source: source,
          note: note,
          start: start,
          end: start + term.length
        ));
        from = start + term.length;
      }
    }
  }
  candidates.sort((a, b) {
    final length = (b.end - b.start).compareTo(a.end - a.start);
    if (length != 0) return length;
    final source = a.source.compareTo(b.source);
    if (source != 0) return source;
    final start = a.start.compareTo(b.start);
    return start != 0 ? start : a.note.compareTo(b.note);
  });
  final occupied = <({int source, int note, int start, int end})>[];
  for (final candidate in candidates) {
    if (occupied.any((other) =>
        other.source == candidate.source &&
        candidate.start < other.end &&
        other.start < candidate.end)) {
      continue;
    }
    occupied.add(candidate);
  }
  occupied.sort((a, b) {
    final source = a.source.compareTo(b.source);
    return source != 0 ? source : a.start.compareTo(b.start);
  });
  final used = <int>{};
  final result = <ReadingNotePlacement>[];
  for (final match in occupied) {
    if (!used.add(match.note)) continue;
    result.add(ReadingNotePlacement(
        match.source,
        CultureAnnotation(
            text: notes[match.note].text,
            term: notes[match.note].term,
            start: match.start,
            end: match.end)));
  }
  // Unlocatable legacy commentary stays visible, without an invented marker.
  for (var index = 0; index < notes.length; index++) {
    if (!used.contains(index)) {
      result.add(ReadingNotePlacement(
          -1, CultureAnnotation(text: notes[index].text, start: 0, end: 0)));
    }
  }
  return result;
}

List<CultureAnnotation>? mergePassageAnnotations(
    List<CulturePassage> passages) {
  if (passages.any((passage) => passage.annotations == null)) return null;
  final result = <CultureAnnotation>[];
  var offset = 0;
  for (final passage in passages) {
    result.addAll(passage.annotations!.map((note) => note.shifted(offset)));
    offset += passage.original.length + 1; // joined with a newline
  }
  return result;
}
