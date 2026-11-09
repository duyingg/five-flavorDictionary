import '../../domain/culture_content.dart';
import '../../domain/poetry_item.dart';
import '../../domain/poetry_text.dart';
import '../../domain/poetry_vocabulary.dart';
import '../../domain/script.dart';
import '../../domain/script_converter.dart';
import '../../reading/domain/reading_document.dart';
import '../reading/reading_document_compiler.dart';
import '../reading_note_layout.dart';

/// Compiles one displayed edition. Null selections permit automatic matching;
/// an explicit empty selection forbids it, as does a missing vocabulary.
ReadingDocument compilePoetryReading({
  required PoetryItem item,
  required ScriptConverter converter,
  required ScriptDisplay script,
  List<PoetryVocabularyEntry>? selected,
  PoetryVocabulary? vocabulary,
  String noteStatus = '',
}) {
  String display(String text) => converter.convert(text, script);
  List<String> lines(String text) => text
      .split('\n')
      .where((line) => line.trim().isNotEmpty)
      .toList(growable: false);
  final original = lines(readablePoetrySource(item.content));
  final sources = original.map(display).toList(growable: false);
  final matchLines = original
      .map((line) => line.replaceAllMapped(
          RegExp('〔原文(?:缺字|残缺)〕'), (match) => ' ' * match[0]!.length))
      .toList();
  final matches = selected == null
      ? vocabulary?.match(matchLines, title: item.title) ??
          const <PoetryVocabularyMatch>[]
      : locateSelectedPoetryTerms(selected, matchLines, converter.toSimplified);
  final placements = [
    for (final match in matches)
      ReadingNotePlacement(
          match.line,
          CultureAnnotation(
                  text: poetryVocabularyText(match.entry),
                  term: match.entry.term,
                  start: match.start,
                  end: match.end)
              // Title matches and unresolved curated terms stay unbound. Their
              // offsets must never be interpreted against an empty source string.
              .converted(
                  match.line < 0 ? item.title : original[match.line], display)),
  ];
  final translated = lines(display(item.translation));
  return ReadingDocumentCompiler.article(
      id: item.id,
      sources: sources,
      translations: translated.length == sources.length && translated.isNotEmpty
          ? translated
          : null,
      translation: display(item.translation),
      placements: placements,
      noteStatus: noteStatus,
      appreciation: display(item.appreciation));
}
