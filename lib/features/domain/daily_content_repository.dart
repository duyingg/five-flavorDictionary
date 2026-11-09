import 'daily_content.dart';

abstract interface class DailyContentRepository {
  Future<List<DailyContent>> getByType(DailyContentType type);
}
