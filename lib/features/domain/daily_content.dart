enum DailyContentType { character, word, idiom, verse }

extension DailyContentTypeLabel on DailyContentType {
  String get label => switch (this) {
        DailyContentType.character => '汉字',
        DailyContentType.word => '词语',
        DailyContentType.idiom => '成语',
        DailyContentType.verse => '诗句',
      };
}

class DailyContent {
  const DailyContent({
    required this.id,
    required this.type,
    required this.title,
    required this.summary,
    required this.sourceId,
    this.pronunciation,
    this.author,
    this.sourceTitle,
  });
  final String id;
  final DailyContentType type;
  final String title;
  final String summary;
  final String? pronunciation;
  final String? author;
  final String? sourceTitle;
  final String sourceId;
}
