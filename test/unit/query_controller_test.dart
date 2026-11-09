import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/core/async/query_controller.dart';

void main() {
  test(
      'A -> B -> A accepts only the last request identity, including late errors',
      () async {
    final jobs = <Completer<String>>[];
    final tokens = <QueryCancellation>[];
    final controller = QueryController<String, String>((query, token) {
      tokens.add(token);
      final job = Completer<String>();
      jobs.add(job);
      return job.future;
    });
    addTearDown(controller.dispose);
    final first = controller.run('A');
    final second = controller.run('B');
    final third = controller.run('A');
    await Future.wait([first, second]); // Superseded callers are released now.
    expect(tokens.take(2).every((token) => token.isCancelled), isTrue);
    jobs[2].complete('new A');
    await third;
    jobs[0].complete('old A');
    jobs[1].completeError(StateError('late B failure'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.snapshot.data, 'new A');
    expect(controller.snapshot.error, isNull);
  });

  testWidgets('debounce invalidates an in-flight result immediately',
      (tester) async {
    final pending = Completer<String>();
    final executed = <String>[];
    final controller = QueryController<String, String>((query, token) async {
      executed.add(query);
      return query == 'old' ? pending.future : query;
    });
    addTearDown(controller.dispose);
    controller.run('old');
    controller.run('new', delay: const Duration(milliseconds: 220));
    pending.complete('obsolete');
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.snapshot.data, isNull);
    expect(controller.snapshot.isLoading, isTrue);
    await tester.pump(const Duration(milliseconds: 120));
    expect(controller.snapshot.data, 'new');
    expect(executed, ['old', 'new']);
  });

  testWidgets('dispose cancels a scheduled query and releases its caller',
      (tester) async {
    var calls = 0;
    final controller = QueryController<String, String>((query, token) async {
      calls++;
      return query;
    });
    final completion =
        controller.run('scheduled', delay: const Duration(seconds: 1));
    controller.dispose();
    await completion;
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);
  });

  test(
      'failure retains data only when requested, and retry reuses failed criteria',
      () async {
    var fail = false;
    final calls = <int>[];
    final controller = QueryController<int, String>((query, token) async {
      calls.add(query);
      if (fail) throw StateError('offline resource failed');
      return '$query';
    });
    addTearDown(controller.dispose);
    await controller.run(1);
    fail = true;
    await controller.run(2, retainData: true);
    expect(controller.snapshot.phase, QueryPhase.failed);
    expect(controller.snapshot.data, '1');
    fail = false;
    await controller.retry();
    expect(controller.snapshot.data, '2');
    expect(calls, [1, 2, 2]);
    controller.clear();
    expect(controller.snapshot.phase, QueryPhase.idle);
    expect(controller.snapshot.data, isNull);
  });
}
