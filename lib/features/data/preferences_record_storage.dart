import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/versioned_record.dart';

class PreferencesRecordStorage implements RecordStorage {
  const PreferencesRecordStorage(this.preferences);
  final SharedPreferences preferences;
  @override
  Future<String?> read(String key) async {
    final value = preferences.get(key);
    if (value == null || value is String) return value as String?;
    // Treat a wrong-typed stored value as corruption, not an absent record.
    return '!invalid-type';
  }

  @override
  Future<void> write(String key, String value) async {
    if (!await preferences.setString(key, value)) {
      throw StateError('无法保存用户数据：$key');
    }
  }
}
