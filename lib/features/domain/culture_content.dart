enum CultureCategory { schools, classics, tangPoems, other }

extension CultureCategoryLabel on CultureCategory {
  String get label => switch (this) {
        CultureCategory.schools => '诸子百家',
        CultureCategory.classics => '典籍',
        CultureCategory.tangPoems => '诗词',
        CultureCategory.other => '其他',
      };
}

class CultureItem {
  const CultureItem(
      {required this.id,
      required this.category,
      required this.title,
      required this.subtitle,
      required this.summary,
      required this.content,
      required this.sourceId,
      this.readingContent,
      this.notes = '',
      this.translation = '',
      this.appreciation = '',
      this.passagesAsset,
      this.passages = const []});
  final String id;
  final CultureCategory category;
  final String title;
  final String subtitle;
  final String summary;
  final String content;
  final String sourceId;
  final String? readingContent;
  final String notes;
  final String translation;
  final String appreciation;
  final String? passagesAsset;
  final List<CulturePassage> passages;

  CultureItem withPassages(List<CulturePassage> value) => CultureItem(
        id: id,
        category: category,
        title: title,
        subtitle: subtitle,
        summary: summary,
        content: content,
        sourceId: sourceId,
        readingContent: readingContent,
        notes: notes,
        translation: translation,
        appreciation: appreciation,
        passagesAsset: passagesAsset,
        passages: value,
      );
}

class CulturePassage {
  const CulturePassage({
    required this.original,
    required this.translation,
    this.heading = '',
    this.annotations,
  });

  final String heading;
  final String original;
  final String translation;
  // Null denotes legacy content without explicit lexical bindings.
  final List<CultureAnnotation>? annotations;
}

class CultureAnnotation {
  const CultureAnnotation(
      {required this.text,
      required this.start,
      required this.end,
      this.term = '',
      this.referenceId = '',
      this.senseId = '',
      this.senseNumber = 0});
  final String text;
  final String term;
  // UTF-16 offsets into the unmodified passage original, end exclusive.
  final int start;
  final int end;
  final String referenceId;
  final String senseId;
  final int senseNumber;

  CultureAnnotation shifted(int offset) => CultureAnnotation(
      text: text,
      term: term,
      start: start + offset,
      end: end + offset,
      referenceId: referenceId,
      senseId: senseId,
      senseNumber: senseNumber);

  CultureAnnotation converted(
          String original, String Function(String) display) =>
      CultureAnnotation(
          text: display(text),
          term: display(term),
          start: display(original.substring(0, start)).length,
          end: display(original.substring(0, end)).length,
          referenceId: referenceId,
          senseId: senseId,
          senseNumber: senseNumber);
}

enum CultureDisplayMode { reading, notes, translation }

extension CultureDisplayModeLabel on CultureDisplayMode {
  String get label => switch (this) {
        CultureDisplayMode.reading => '读音',
        CultureDisplayMode.notes => '注释',
        CultureDisplayMode.translation => '翻译',
      };
}
