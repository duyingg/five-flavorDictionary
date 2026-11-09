import '../../domain/script.dart';
import 'dart:math' as math;

import '../../../core/async/query_controller.dart';
import '../../domain/poetry_browse_repository.dart';
import '../../domain/poetry_query.dart';
import '../../domain/script_converter.dart';

class PoetryBrowseSession {
  PoetryBrowseSession(
      {this.initialQuery = const PoetryQuery(), this.pageSize = 100});
  final PoetryQuery initialQuery;
  final int pageSize;
}

class PoetryBrowseRequest {
  const PoetryBrowseRequest(
      {required this.query,
      required this.fullLibrary,
      required this.display,
      this.pageSize = 100});
  final PoetryQuery query;
  final bool fullLibrary;
  final ScriptDisplay display;
  final int pageSize;
}

class PoetryBrowsePage {
  const PoetryBrowsePage(
      this.request, this.matches, this.converter, this.visibleCount);
  final PoetryBrowseRequest request;
  final PoetryMatches matches;
  final ScriptConverter converter;
  final int visibleCount;
  bool get hasMore => visibleCount < matches.length;
  PoetryBrowsePage more() => PoetryBrowsePage(request, matches, converter,
      math.min(visibleCount + request.pageSize, matches.length));
}

class BrowsePoetry {
  const BrowsePoetry(this.repository, this.loadConverter);
  final PoetryBrowseRepository repository;
  final Future<ScriptConverter> Function() loadConverter;
  Future<PoetryBrowsePage> call(
      PoetryBrowseRequest request, QueryCancellation cancellation) async {
    if (request.pageSize < 1) {
      throw ArgumentError.value(request.pageSize, 'pageSize');
    }
    final converter = await loadConverter();
    cancellation.throwIfCancelled();
    final q = request.query;
    final matches = await repository.search(
        PoetryQuery(
          text: converter
              .toSimplified(q.text)
              .toLowerCase()
              .replaceAll(RegExp(r'\s+'), ''),
          author: converter.toSimplified(q.author),
          exactAuthor: q.exactAuthor,
          dynasty: converter.toSimplified(q.dynasty),
          form: q.form,
          style: q.style,
          theme: q.theme,
          emotion: q.emotion,
          translatedOnly: q.translatedOnly,
          order: q.order,
        ),
        fullLibrary: request.fullLibrary,
        cancellation: cancellation);
    cancellation.throwIfCancelled();
    return PoetryBrowsePage(request, matches, converter,
        math.min(request.pageSize, matches.length));
  }
}

class PoetryBrowseController
    extends QueryController<PoetryBrowseRequest, PoetryBrowsePage> {
  PoetryBrowseController(BrowsePoetry useCase) : super(useCase.call);
  Future<void> browse(PoetryBrowseRequest request,
          {Duration delay = Duration.zero}) =>
      run(request,
          delay: delay,
          retainData: state.data?.request.fullLibrary == request.fullLibrary);

  void loadMore() {
    final data = state.data;
    if (state.isLoading || data == null || !data.hasMore) return;
    state = QueryState(
        query: state.query,
        data: data.more(),
        error: state.error,
        stackTrace: state.stackTrace,
        phase: state.phase,
        revision: state.revision);
  }
}
