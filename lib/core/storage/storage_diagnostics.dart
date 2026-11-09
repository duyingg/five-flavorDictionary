import 'dart:async';

import 'versioned_record.dart';

enum StorageIssueKind {
  recovered,
  unavailable,
  legacyDamaged,
  optionalAssets,
  cleanup
}

class StorageIssue {
  const StorageIssue(this.id, this.area, this.kind, this.message);
  final String id;
  final String area;
  final StorageIssueKind kind;
  final String message;
}

/// Per-container operational state. It contains no personal record contents.
class StorageDiagnostics {
  final _issues = <String, StorageIssue>{};
  final _changes = StreamController<List<StorageIssue>>.broadcast();
  bool _closed = false;
  List<StorageIssue> get issues => List.unmodifiable(_issues.values);

  Stream<List<StorageIssue>> watch() => Stream.multi((controller) {
        final subscription = _changes.stream.listen(controller.add,
            onError: controller.addError, onDone: controller.close);
        controller.add(issues);
        controller.onCancel = subscription.cancel;
      });

  void report(StorageIssue issue) {
    if (_closed) return;
    final previous = _issues[issue.id];
    if (previous?.kind == issue.kind && previous?.message == issue.message) {
      return;
    }
    _issues[issue.id] = issue;
    _changes.add(issues);
  }

  void clear(String id) {
    if (!_closed && _issues.remove(id) != null) _changes.add(issues);
  }

  /// Recovery can discard a failed latest edit. Keep that notice until the
  /// user acknowledges it, even if a subsequent commit repairs the primary.
  void resolve(String id) {
    final kind = _issues[id]?.kind;
    if (kind != StorageIssueKind.recovered &&
        kind != StorageIssueKind.legacyDamaged) {
      clear(id);
    }
  }

  Future<StoredRecord<T>?> read<T>(
      VersionedRecord<T> record, RecordStorage storage, String area,
      {Future<void> Function(T)? validateReferences}) async {
    try {
      final value =
          await record.read(storage, validateReferences: validateReferences);
      if (value?.recovered == true) {
        report(StorageIssue(record.key, area, StorageIssueKind.recovered,
            '已从恢复副本读取；最近一次未完整保存的修改可能未恢复。'));
      } else {
        resolve(record.key);
      }
      return value;
    } on Object {
      report(StorageIssue(record.key, area, StorageIssueKind.unavailable,
          '暂时无法读取，原有数据已保留。请重试，勿通过清空应用数据解决。'));
      rethrow;
    }
  }

  void close() {
    _closed = true;
    unawaited(_changes.close());
  }
}
