import 'package:wuwei_dictionary/features/domain/script.dart';
import 'package:wuwei_dictionary/features/domain/poetry_item.dart';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/core/async/query_controller.dart';
import 'package:wuwei_dictionary/features/culture/application/poetry_browse.dart';
import 'package:wuwei_dictionary/features/domain/poetry_browse_repository.dart';
import 'package:wuwei_dictionary/features/domain/poetry_query.dart';
import 'package:wuwei_dictionary/features/domain/script_converter.dart';

class _Converter implements ScriptConverter {
  @override
  String convert(String text, ScriptDisplay display) => text;
  @override
  String toSimplified(String text) => text.replaceAll('獨', '独');
  @override
  String toTraditional(String text) => text;
}

class _Matches implements PoetryMatches {
  _Matches(this.tag, this.length);
  final String tag;
  @override
  final int length;
  @override
  int get catalogLength => 500;
  int decodes = 0;
  @override
  PoetryItem itemAt(int index) {
    decodes++;
    throw StateError('No visible row was requested in this test');
  }
}

class _Repository implements PoetryBrowseRepository {
  final requests = <({
    PoetryQuery query,
    bool full,
    QueryCancellation token,
    Completer<PoetryMatches> result
  })>[];
  @override
  Future<PoetryMatches> search(PoetryQuery query,
      {required bool fullLibrary, required QueryCancellation cancellation}) {
    final result = Completer<PoetryMatches>();
    requests.add(
        (query: query, full: fullLibrary, token: cancellation, result: result));
    return result.future;
  }
}

PoetryBrowseRequest request(bool full, {String text = ''}) =>
    PoetryBrowseRequest(
        fullLibrary: full,
        display: ScriptDisplay.simplified,
        query: PoetryQuery(text: text));

void main() {
  test('standard -> full -> standard cannot accept the first standard result',
      () async {
    final repository = _Repository();
    final controller = PoetryBrowseController(
        BrowsePoetry(repository, () async => _Converter()));
    addTearDown(controller.dispose);
    controller.browse(request(false));
    await Future<void>.delayed(Duration.zero);
    controller.browse(request(true));
    await Future<void>.delayed(Duration.zero);
    final latest = controller.browse(request(false, text: ' 獨 ABC '));
    await Future<void>.delayed(Duration.zero);
    expect(repository.requests.map((r) => r.full), [false, true, false]);
    expect(repository.requests.last.query.text, '独abc');
    repository.requests.last.result.complete(_Matches('latest standard', 201));
    await latest;
    repository.requests.first.result.complete(_Matches('obsolete standard', 9));
    repository.requests[1].result
        .completeError(StateError('obsolete full failure'));
    await Future<void>.delayed(Duration.zero);
    expect(
        (controller.snapshot.data!.matches as _Matches).tag, 'latest standard');
    expect(
        repository.requests.take(2).every((r) => r.token.isCancelled), isTrue);
    expect(controller.snapshot.error, isNull);
  });

  test('pagination reveals indexed rows without decoding the whole library',
      () async {
    final repository = _Repository();
    final controller = PoetryBrowseController(
        BrowsePoetry(repository, () async => _Converter()));
    addTearDown(controller.dispose);
    final loading = controller.browse(request(true));
    await Future<void>.delayed(Duration.zero);
    final matches = _Matches('library', 201);
    repository.requests.single.result.complete(matches);
    await loading;
    expect(controller.snapshot.data!.visibleCount, 100);
    controller.loadMore();
    expect(controller.snapshot.data!.visibleCount, 200);
    controller.loadMore();
    expect(controller.snapshot.data!.visibleCount, 201);
    expect(controller.snapshot.data!.hasMore, isFalse);
    expect(matches.decodes, 0);
    expect(repository.requests, hasLength(1));
  });

  test('conversion failure is visible and retry can recover', () async {
    var attempt = 0;
    final repository = _Repository();
    final controller =
        PoetryBrowseController(BrowsePoetry(repository, () async {
      if (++attempt == 1) throw StateError('conversion unavailable');
      return _Converter();
    }));
    addTearDown(controller.dispose);
    await controller.browse(request(false));
    expect(controller.snapshot.phase, QueryPhase.failed);
    expect(repository.requests, isEmpty);
    final retry = controller.retry();
    await Future<void>.delayed(Duration.zero);
    repository.requests.single.result.complete(_Matches('recovered', 3));
    await retry;
    expect(controller.snapshot.phase, QueryPhase.ready);
    expect(controller.snapshot.data!.visibleCount, 3);
  });
}
