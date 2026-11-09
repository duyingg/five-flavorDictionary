import 'culture_content.dart';

abstract interface class CultureRepository {
  Future<List<CultureItem>> getByCategory(CultureCategory category);
  Future<CultureItem?> getById(String id);
}
