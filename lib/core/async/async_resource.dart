/// Shares an in-flight/successful load, but permits retry after failure.
/// Retrying is caller driven: this never loops or hides the original error.
class AsyncResource<T> {
  Future<T>? _pending;

  Future<T> load(Future<T> Function() loader) {
    return _pending ??= Future<T>.sync(loader).then((value) => value,
        onError: (Object error, StackTrace stack) {
      _pending = null;
      Error.throwWithStackTrace(error, stack);
    });
  }
}
