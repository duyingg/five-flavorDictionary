import 'daily_content.dart';
import 'word_entry.dart';

abstract interface class DailyWordSelection {
  int count(DailyContentType type);
  WordEntry entryAt(DailyContentType type, int position);
}

abstract interface class DailyWordRepository {
  Future<DailyWordSelection> dailyCatalog();
}
