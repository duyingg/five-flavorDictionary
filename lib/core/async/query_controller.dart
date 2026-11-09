import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'query_cancellation.dart';
export 'query_cancellation.dart';

enum QueryPhase { idle, loading, ready, failed }

class QueryState<Q, R> {
  const QueryState(
      {this.query,
      this.data,
      this.error,
      this.stackTrace,
      this.phase = QueryPhase.idle,
      this.revision = 0});
  final Q? query;
  final R? data;
  final Object? error;
  final StackTrace? stackTrace;
  final QueryPhase phase;
  final int revision;
  bool get isLoading => phase == QueryPhase.loading;
}

/// A request owns an identity, cancellation token and completion. Identity is
/// independent of the query value: A -> B -> A must not accept the first A.
class QueryController<Q, R> extends StateNotifier<QueryState<Q, R>> {
  QueryController(this._execute) : super(QueryState<Q, R>());
  final Future<R> Function(Q, QueryCancellation) _execute;
  QueryCancellation? _active;
  Completer<void>? _completion;
  Timer? _debounce;
  int _revision = 0;
  QueryState<Q, R> get snapshot => state;

  Future<void> run(Q query,
      {Duration delay = Duration.zero, bool retainData = false}) {
    if (!mounted) return Future.value();
    _cancelActive();
    final cancellation = _active = QueryCancellation();
    final completion = _completion = Completer<void>();
    final previous = retainData ? state.data : null;
    final revision = ++_revision;
    state = QueryState(
        query: query,
        data: previous,
        phase: QueryPhase.loading,
        revision: revision);
    Future<void> execute() async {
      try {
        cancellation.throwIfCancelled();
        final result = await _execute(query, cancellation);
        if (mounted &&
            identical(_active, cancellation) &&
            !cancellation.isCancelled) {
          state = QueryState(
              query: query,
              data: result,
              phase: QueryPhase.ready,
              revision: revision);
        }
      } catch (error, stack) {
        if (mounted &&
            identical(_active, cancellation) &&
            !cancellation.isCancelled) {
          state = QueryState(
              query: query,
              data: previous,
              error: error,
              stackTrace: stack,
              phase: QueryPhase.failed,
              revision: revision);
        }
      } finally {
        if (!completion.isCompleted) completion.complete();
      }
    }

    if (delay == Duration.zero) {
      unawaited(execute());
    } else {
      _debounce = Timer(delay, execute);
    }
    return completion.future;
  }

  Future<void> retry() => state.query == null
      ? Future.value()
      : run(state.query as Q, retainData: state.data != null);

  void _cancelActive() {
    _debounce?.cancel();
    _debounce = null;
    _active?.cancel();
    final completion = _completion;
    if (completion != null && !completion.isCompleted) completion.complete();
  }

  void clear() {
    _cancelActive();
    if (mounted) state = QueryState(revision: ++_revision);
  }

  @override
  void dispose() {
    _cancelActive();
    super.dispose();
  }
}
