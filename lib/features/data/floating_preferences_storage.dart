import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/storage_diagnostics.dart';
import '../../core/storage/versioned_record.dart';
import '../domain/floating_preferences.dart';
import 'floating_preferences_codec.dart';
import 'preference_record.dart';

class FloatingPreferencesStorage implements FloatingPreferencesRepository {
  FloatingPreferencesStorage(
      {StorageDiagnostics? diagnostics,
      RecordStorage Function(SharedPreferences)? storage})
      : _values = PreferenceRecord(
            record: record,
            group: 'floating',
            area: '悬浮偏好',
            diagnostics: diagnostics,
            storage: storage,
            legacy: (prefs) {
              final raw = prefs.get(FloatingPreferencesCodec.legacyKey);
              return raw == null ? null : FloatingPreferencesCodec.legacy(raw);
            });
  static const record = VersionedRecord<FloatingPreferences>(
      key: 'v4.floating.preferences',
      decode: FloatingPreferencesCodec.decode,
      encode: FloatingPreferencesCodec.encode);
  final PreferenceRecord<FloatingPreferences> _values;
  @override
  Future<FloatingPreferences?> read() => _values.read();
  @override
  Future<FloatingPreferences> initialize(FloatingPreferences initial) =>
      _values.initialize(initial);
  @override
  Future<FloatingPreferences> update(
          FloatingPreferences Function(FloatingPreferences) change) =>
      _values
          .update((current) => change(current ?? const FloatingPreferences()));
}
