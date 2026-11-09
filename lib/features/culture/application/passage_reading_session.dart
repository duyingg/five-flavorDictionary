import 'dart:async';

import '../../../core/async/query_cancellation.dart';

/// Owns pronunciation work for one immutable edition of a document. A viewport
/// can prefetch nearby paragraphs without owning Futures or reporting background
/// errors. Failures stay available to the reader until an explicit retry.
class PassageReadingSession {
  PassageReadingSession(Iterable<String> sources, this._resolve,
      {this.capacity = 48, this.concurrency = 4, this.prefetchRadius = 8})
      : _sources = List.unmodifiable(sources) {
    if (capacity < 1 || concurrency < 1 || prefetchRadius < 0) {
      throw ArgumentError('Invalid pronunciation session limits');
    }
  }

  final List<String> _sources;
  final Future<List<String>> Function(String) _resolve;
  final int capacity;
  final int concurrency;
  final int prefetchRadius;
  final _entries = <int, _Request>{};
  final _pending = <_Request>[];
  int _active = 0;
  bool _disposed = false;

  int get retainedCount => _entries.length;
  int get activeCount => _active;

  void _check(int index) {
    if (_disposed) throw StateError('Pronunciation session is closed');
    RangeError.checkValidIndex(index, _sources);
  }

  Future<List<String>> reading(int index) {
    _check(index);
    final request = _request(index);
    if (_pending.remove(request)) _pending.insert(0, request);
    _trim(index);
    _pump();
    return request.result.future;
  }

  void prepareAt(int index) {
    _check(index);
    _request(index);
    for (var distance = 1;
        distance <= prefetchRadius && distance * 2 < capacity;
        distance++) {
      if (index + distance < _sources.length) _request(index + distance);
      if (index - distance >= 0) _request(index - distance);
    }
    _trim(index);
    _pending.sort(
        (a, b) => (a.index - index).abs().compareTo((b.index - index).abs()));
    _pump();
  }

  Future<List<String>> retry(int index) {
    _check(index);
    final previous = _entries.remove(index);
    if (previous != null) _retire(previous);
    return reading(index);
  }

  _Request _request(int index) => _entries.putIfAbsent(index, () {
        final request = _Request(index);
        // Attach immediately, even for a prefetched paragraph which never gets
        // a widget. This observes the error without replacing the original Future.
        unawaited(request.result.future
            .then<void>((_) {}, onError: (Object error, StackTrace stack) {}));
        _pending.add(request);
        return request;
      });

  void _trim(int focus) {
    while (_entries.length > capacity) {
      final index = _entries.keys
          .reduce((a, b) => (a - focus).abs() >= (b - focus).abs() ? a : b);
      _retire(_entries.remove(index)!);
    }
  }

  void _retire(_Request request) {
    _pending.remove(request);
    if (!request.result.isCompleted) {
      request.result.completeError(const QueryCancelled());
    }
  }

  void _pump() {
    while (!_disposed && _active < concurrency && _pending.isNotEmpty) {
      final request = _pending.removeAt(0);
      _active++;
      unawaited(
          Future<List<String>>.sync(() => _resolve(_sources[request.index]))
              .then<void>((value) {
        if (!request.result.isCompleted) {
          request.result.complete(List<String>.unmodifiable(value));
        }
      }, onError: (Object error, StackTrace stack) {
        if (!request.result.isCompleted) {
          request.result.completeError(error, stack);
        }
      }).whenComplete(() {
        _active--;
        _pump();
      }));
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final request in _entries.values) {
      _retire(request);
    }
    _entries.clear();
    _pending.clear();
  }
}

class _Request {
  _Request(this.index);
  final int index;
  final result = Completer<List<String>>();
}
