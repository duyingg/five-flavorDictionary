import '../../domain/culture_content.dart';

abstract final class CultureJsonCodec {
  static CultureItem item(Map<String, dynamic> json) => CultureItem(
        id: json['id'] as String,
        category: CultureCategory.values.byName(json['category'] as String),
        title: json['title'] as String,
        subtitle: json['subtitle'] as String,
        summary: json['summary'] as String,
        content: json['content'] as String,
        sourceId: json['sourceId'] as String,
        readingContent: json['readingContent'] as String?,
        notes: json['notes'] as String? ?? '',
        translation: json['translation'] as String? ?? '',
        appreciation: json['appreciation'] as String? ?? '',
        passagesAsset: json['passagesAsset'] as String?,
        passages: (json['passages'] as List? ?? const [])
            .whereType<Map>()
            .map((item) =>
                CultureJsonCodec.passage(Map<String, dynamic>.from(item)))
            .toList(growable: false),
      );

  static CulturePassage passage(Map<String, dynamic> json) => CulturePassage(
        heading: json['heading'] as String? ?? '',
        original: json['original'] as String? ?? '',
        translation: json['translation'] as String? ?? '',
      );

  static CultureAnnotation annotation(Map<String, dynamic> json) =>
      CultureAnnotation(
          text: json['text'] as String,
          term: json['term'] as String? ?? '',
          start: json['start'] as int,
          end: json['end'] as int,
          referenceId: json['referenceId'] as String? ?? '',
          senseId: json['senseId'] as String? ?? '',
          senseNumber: json['senseNumber'] as int? ?? 0);
}
