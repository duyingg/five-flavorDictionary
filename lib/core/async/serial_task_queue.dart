import 'dart:async';
import 'dart:collection';

/// Serializes mutations without allowing one failed task to poison the queue.
/// The caller still receives the original failure and can present it in the UI.
class SerialTaskQueue {
  final _pending = Queue<void Function()>();
  bool _running = false;

  Future<T> add<T>(Future<T> Function() task) {
    final result = Completer<T>();
    // Keep the caller's zone (error handling/test clock) for each task. Holding
    // a completed Future from a disposed zone as a permanent tail can strand
    // subsequent callers on that zone's scheduler.
    final zone = Zone.current;
    _pending.add(() => zone.run(() async {
          try {
            final value = await task();
            _finish();
            result.complete(value);
          } catch (error, stack) {
            _finish();
            result.completeError(error, stack);
          }
        }));
    if (!_running) _next();
    return result.future;
  }

  void _next() {
    if (_pending.isEmpty) return;
    _running = true;
    _pending.removeFirst()();
  }

  void _finish() {
    _running = false;
    _next();
  }
}
