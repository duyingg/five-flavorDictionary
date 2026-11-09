import 'dart:convert';

/// The backend must replace each individual value atomically. A transaction
/// owner serializes the complete read/modify/commit across all participating
/// clients; this class intentionally does not invent an isolate-local lock.
abstract interface class RecordStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class UnsupportedRecordVersion implements Exception {
  const UnsupportedRecordVersion(this.key, this.version);
  final String key;
  final int version;
  @override
  String toString() => '用户数据 $key 使用了不支持的版本 $version';
}

class CorruptRecord implements Exception {
  const CorruptRecord(this.key);
  final String key;
  @override
  String toString() => '用户数据 $key 及其恢复副本均无法读取，原数据已保留';
}

class StoredRecord<T> {
  const StoredRecord(this.value, this.revision, this.encoded,
      {this.recovered = false});
  final T value;
  final int revision;
  final String encoded;
  final bool recovered;
}

/// Copy the last valid commit to recovery, then replace the complete primary
/// record. A failed preparation cannot change the committed value. A corrupt
/// primary recovers from the last validated commit, never from partial fields.
/// Unsupported future schemas fail closed instead of downgrading user data.
class VersionedRecord<T> {
  const VersionedRecord(
      {required this.key,
      required this.decode,
      required this.encode,
      this.schema = 1});
  final String key;
  final int schema;
  final T Function(Object?) decode;
  final Object? Function(T) encode;
  String get backupKey => '$key.recovery';

  StoredRecord<T> _decode(String text, {bool recovered = false}) {
    final envelope = jsonDecode(text);
    if (envelope is! Map<String, dynamic> || envelope['schema'] is! int) {
      throw const FormatException('Invalid record envelope');
    }
    if (envelope['schema'] != schema) {
      throw UnsupportedRecordVersion(key, envelope['schema'] as int);
    }
    final revision = envelope['revision'];
    if (revision is! int || revision < 1 || !envelope.containsKey('data')) {
      throw const FormatException('Invalid record revision');
    }
    return StoredRecord(decode(envelope['data']), revision, text,
        recovered: recovered);
  }

  Future<StoredRecord<T>?> read(RecordStorage storage,
      {Future<void> Function(T)? validateReferences}) async {
    final primary = await storage.read(key);
    if (primary != null) {
      try {
        final current = _decode(primary);
        await validateReferences?.call(current.value);
        return current;
      } on FormatException {
        // Only malformed data may recover; IO and future-schema errors surface.
      }
    }
    final backup = await storage.read(backupKey);
    if (backup != null) {
      try {
        final current = _decode(backup, recovered: true);
        await validateReferences?.call(current.value);
        return current;
      } on FormatException {
        // Keep both original values for diagnosis and explicit recovery.
      }
    }
    if (primary != null || backup != null) throw CorruptRecord(key);
    return null;
  }

  /// Maintenance may inspect the previous commit's references. Unlike read(),
  /// this never falls back or hides a damaged/future recovery record.
  Future<StoredRecord<T>?> readRecovery(RecordStorage storage,
      {Future<void> Function(T)? validateReferences}) async {
    final text = await storage.read(backupKey);
    if (text == null) return null;
    final previous = _decode(text, recovered: true);
    await validateReferences?.call(previous.value);
    return previous;
  }

  Future<StoredRecord<T>> commit(RecordStorage storage, T value,
      {Future<void> Function(T)? validateReferences}) async {
    final previous =
        await read(storage, validateReferences: validateReferences);
    final text = jsonEncode({
      'schema': schema,
      'revision': (previous?.revision ?? 0) + 1,
      'data': encode(value),
    });
    final next = _decode(text); // Validate before any mutation.
    await validateReferences?.call(next.value);
    if (previous != null) await storage.write(backupKey, previous.encoded);
    await storage.write(key, text); // The only commit point.
    return next;
  }
}
