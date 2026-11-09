import '../../domain/daily_content.dart';

abstract final class DailyContentCodec {
  static DailyContent decode(Map<String, dynamic> json) => DailyContent(
        id: json['id'] as String,
        type: DailyContentType.values.byName(json['type'] as String),
        title: json['title'] as String,
        summary: json['summary'] as String,
        pronunciation: json['pronunciation'] as String?,
        author: json['author'] as String?,
        sourceTitle: json['sourceTitle'] as String?,
        sourceId: json['sourceId'] as String,
      );
}
