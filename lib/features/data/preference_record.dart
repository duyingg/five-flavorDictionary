import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/storage_diagnostics.dart';
import '../../core/storage/versioned_record.dart';
import 'preference_transactions.dart';
import 'preferences_record_storage.dart';

/// A typed aggregate with pure reads and a transaction around fresh read/modify/commit.
class PreferenceRecord<T> {
  PreferenceRecord(
      {required this.record,
      required this.group,
      required this.area,
      required this.legacy,
      this.diagnostics,
      RecordStorage Function(SharedPreferences)? storage})
      : _storage = storage ?? PreferencesRecordStorage.new;
  final VersionedRecord<T> record;
  final String group;
  final String area;
  final T? Function(SharedPreferences) legacy;
  final StorageDiagnostics? diagnostics;
  final RecordStorage Function(SharedPreferences) _storage;

  Future<StoredRecord<T>?> _current(SharedPreferences prefs) =>
      diagnostics == null
          ? record.read(_storage(prefs))
          : diagnostics!.read(record, _storage(prefs), area);

  T? _legacy(SharedPreferences prefs) {
    try {
      return legacy(prefs);
    } on Object {
      diagnostics?.report(StorageIssue(
          record.key, area, StorageIssueKind.legacyDamaged, '旧版数据无法读取，原值已保留。'));
      rethrow;
    }
  }

  Future<T?> read() async {
    final prefs = await PreferenceTransactions.fresh();
    return (await _current(prefs))?.value ?? _legacy(prefs);
  }

  Future<T> initialize(T initial) =>
      PreferenceTransactions.write(group, (prefs) async {
        final current = await _current(prefs);
        if (current != null) return current.value;
        return _commit(prefs, _legacy(prefs) ?? initial);
      });

  Future<T> update(T Function(T?) change) =>
      PreferenceTransactions.write(group, (prefs) async {
        final previous = (await _current(prefs))?.value ?? _legacy(prefs);
        return _commit(prefs, change(previous));
      });

  Future<T> _commit(SharedPreferences prefs, T value) async {
    final committed = await record.commit(_storage(prefs), value);
    diagnostics?.resolve(record.key);
    return committed.value;
  }
}
