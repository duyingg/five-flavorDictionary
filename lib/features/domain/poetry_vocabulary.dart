import 'poetry_item.dart';
import '../../core/language/pinyin_utils.dart';

typedef PoetryVocabularyEntry = ({String term, List<String> definitions});
typedef PoetryVocabularyMatch = ({
  int line,
  int start,
  int end,
  PoetryVocabularyEntry entry,
});

class PoetryVocabulary {
  PoetryVocabulary(Iterable<PoetryVocabularyEntry> entries,
      {Map<String, List<String>> pinyin = const {}})
      : entries = List.unmodifiable(entries.map((entry) => (
              term: entry.term,
              definitions: List<String>.unmodifiable(entry.definitions)
            ))),
        _pinyin = {
          for (final item in pinyin.entries)
            item.key: item.value.map(_normalizePinyin).toSet(),
        } {
    for (final entry in this.entries) {
      if (!_twoHanCharacters.hasMatch(entry.term)) continue;
      var node = _root;
      for (final unit in entry.term.codeUnits) {
        node = node.children.putIfAbsent(unit, _TermNode.new);
      }
      node.entry = entry;
    }
  }

  final List<PoetryVocabularyEntry> entries;
  final Map<String, Set<String>> _pinyin;
  static final _twoHanCharacters =
      RegExp(r'\p{Script=Han}[^\p{Script=Han}]*\p{Script=Han}', unicode: true);
  final _root = _TermNode();

  static String _normalizePinyin(String value) => PinyinUtils.normalize(
      value.replaceAll(RegExp("['’·-]"), '').replaceAll('u:', 'ü'));

  List<PoetryVocabularyEntry> search(Set<String> spellings) {
    if (spellings.isEmpty || spellings.every((query) => query.isEmpty)) {
      return entries;
    }
    final pinyin = _normalizePinyin(spellings.first.toLowerCase());
    if (RegExp(r'^[a-z]+$').hasMatch(pinyin)) {
      final exact = <PoetryVocabularyEntry>[];
      final prefix = <PoetryVocabularyEntry>[];
      for (final entry in entries) {
        final keys = _pinyin[entry.term];
        if (keys == null) continue;
        if (keys.contains(pinyin)) {
          exact.add(entry);
        } else if (keys.any((key) => key.startsWith(pinyin))) {
          prefix.add(entry);
        }
      }
      return [...exact, ...prefix];
    }
    return entries
        .where((entry) => spellings.any(entry.term.contains))
        .toList(growable: false);
  }

  /// Match literal keywords. Resolve interval conflicts before keeping the
  /// earliest surviving occurrence of each term in the work.
  List<PoetryVocabularyMatch> match(List<String> lines, {String title = ''}) {
    final seen = <String>{};
    return [
      for (var line = 0; line <= lines.length; line++)
        for (final hit in _matchLine(line == lines.length ? title : lines[line],
            line == lines.length ? -1 : line))
          if (seen.add(hit.entry.term)) hit,
    ];
  }

  Iterable<PoetryVocabularyMatch> _matchLine(String text, int line) sync* {
    final hits = <PoetryVocabularyMatch>[];
    for (var start = 0; start < text.length; start++) {
      var node = _root;
      for (var end = start; end < text.length; end++) {
        final child = node.children[text.codeUnitAt(end)];
        if (child == null) break;
        node = child;
        final entry = node.entry;
        if (entry != null) {
          hits.add((line: line, start: start, end: end + 1, entry: entry));
        }
      }
    }
    final excluded = List.filled(hits.length, false);
    for (var i = 0; i < hits.length; i++) {
      final a = hits[i];
      for (var j = i + 1; j < hits.length; j++) {
        final b = hits[j];
        if (b.start >= a.end) break;
        if (a.entry.term == b.entry.term) continue;
        if (a.end >= b.end) {
          excluded[j] = true;
        } else if (a.start == b.start) {
          excluded[i] = true;
        } else {
          excluded[i] = true;
          excluded[j] = true;
        }
      }
    }
    for (var i = 0; i < hits.length; i++) {
      if (!excluded[i]) yield hits[i];
    }
  }
}

class _TermNode {
  final children = <int, _TermNode>{};
  PoetryVocabularyEntry? entry;
}

class PoetryVocabularySelection {
  PoetryVocabularySelection(
      {required this.title,
      required this.content,
      required Iterable<PoetryVocabularyEntry> entries})
      : entries = List.unmodifiable(entries.map((entry) => (
              term: entry.term,
              definitions: List<String>.unmodifiable(entry.definitions)
            )));
  final String title;
  final String content;
  final List<PoetryVocabularyEntry> entries;
}

class PoetryVocabularySelections {
  PoetryVocabularySelections(Map<String, PoetryVocabularySelection> rows)
      : _rows = Map.unmodifiable(rows);
  final Map<String, PoetryVocabularySelection> _rows;

  // Null allows automatic matching. An empty curated result forbids fallback,
  // including when a known edition no longer matches the reviewed source.
  List<PoetryVocabularyEntry>? forPoem(PoetryItem poem) {
    final row = _rows[poem.id];
    if (row == null) return null;
    if (row.title != poem.title || row.content != poem.content) return const [];
    return row.entries;
  }
}

String poetryVocabularyText(PoetryVocabularyEntry entry) {
  final definitions = entry.definitions;
  if (definitions.length == 1) return '${entry.term}：${definitions.single}';
  return [
    '${entry.term}：',
    for (var i = 0; i < definitions.length; i++) '${i + 1}. ${definitions[i]}',
  ].join('\n');
}

List<PoetryVocabularyMatch> locateSelectedPoetryTerms(
    List<PoetryVocabularyEntry> entries,
    List<String> lines,
    String Function(String) normalize) {
  final normalized = lines.map(normalize).toList();
  final results = <PoetryVocabularyMatch>[];
  for (final entry in entries) {
    final term = entry.term.replaceFirst(RegExp(r'[（(][^（）()]*[）)]$'), '');
    var location = _locateTerm(term, lines);
    if (location == null) {
      final fallback = _locateTerm(normalize(term), normalized);
      if (fallback != null &&
          normalized[fallback.line].length == lines[fallback.line].length) {
        location = fallback;
      }
    }
    results.add((
      line: location?.line ?? -1,
      start: location?.start ?? 0,
      end: location?.end ?? 0,
      entry: entry,
    ));
  }
  return results;
}

({int line, int start, int end})? _locateTerm(String term, List<String> lines) {
  if (term.isEmpty) return null;
  for (var line = 0; line < lines.length; line++) {
    final start = lines[line].indexOf(term);
    if (start >= 0) return (line: line, start: start, end: start + term.length);
  }
  return null;
}
