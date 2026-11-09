class QueryCancelled implements Exception {
  const QueryCancelled();
}

/// Resource loaders may finish for other consumers, while an obsolete consumer
/// can stop expensive processing and must never publish its result.
class QueryCancellation {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
  void throwIfCancelled() {
    if (_cancelled) throw const QueryCancelled();
  }
}
