import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/core/async/query_cancellation.dart';
import 'package:wuwei_dictionary/features/culture/application/passage_reading_session.dart';

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('prefetched failures are observed and remain retryable without a widget',
      () async {
    var fail = true;
    var attempts = 0;
    final session = PassageReadingSession(['甲', '乙', '丙'], (text) async {
      attempts++;
      if (fail) throw StateError('unavailable');
      return ['$text reading'];
    });
    session.prepareAt(1);
    await flush(); // No consumer has subscribed to any paragraph yet.
    expect(attempts, 3);
    await expectLater(session.reading(1), throwsStateError);
    expect(attempts, 3);
    fail = false;
    expect(await session.retry(1), ['乙 reading']);
    expect(attempts, 4);
    session.dispose();
  });

  test('large jumps prioritize the visible paragraph and bound queued work',
      () async {
    final started = <String>[];
    final pending = <String, Completer<List<String>>>{};
    final session =
        PassageReadingSession(List.generate(100, (i) => '$i'), (text) {
      started.add(text);
      return (pending[text] = Completer<List<String>>()).future;
    }, capacity: 5, concurrency: 1, prefetchRadius: 2);
    session.prepareAt(0);
    expect(started, ['0']);
    final obsolete = session.reading(1);
    final cancellation = expectLater(obsolete, throwsA(isA<QueryCancelled>()));
    session.prepareAt(90);
    final visible = session.reading(90);
    expect(session.retainedCount, 5);
    expect(session.activeCount, 1);
    pending['0']!.complete(['old']);
    await flush();
    expect(started, ['0', '90']);
    pending['90']!.complete(['new']);
    expect(await visible, ['new']);
    await cancellation;
    session.dispose();
    for (final item in pending.values) {
      if (!item.isCompleted) item.complete([]);
    }
    await flush();
    expect(started, isNot(contains('1')));
  });

  test('retry cannot publish an old in-flight result into the new request',
      () async {
    final first = Completer<List<String>>();
    final second = Completer<List<String>>();
    var calls = 0;
    final session = PassageReadingSession(
        ['甲'], (_) => ++calls == 1 ? first.future : second.future,
        concurrency: 2);
    final old = session.reading(0);
    final cancelled = expectLater(old, throwsA(isA<QueryCancelled>()));
    final replacement = session.retry(0);
    second.complete(['fresh']);
    expect(await replacement, ['fresh']);
    first.complete(['stale']);
    await flush();
    await cancelled;
    expect(await session.reading(0), ['fresh']);
    session.dispose();
  });

  test(
      'disposal cancels queued work and observes late failures without restarting',
      () async {
    final pending = <Completer<List<String>>>[];
    final session = PassageReadingSession(List.filled(30, '甲'), (_) {
      final value = Completer<List<String>>();
      pending.add(value);
      return value.future;
    }, concurrency: 2);
    session.prepareAt(12);
    expect(pending, hasLength(2));
    session.dispose();
    session.dispose();
    for (final value in pending) {
      value.completeError(StateError('late resource failure'));
    }
    await flush();
    expect(session.activeCount, 0);
    expect(session.retainedCount, 0);
    expect(pending, hasLength(2));
    expect(() => session.reading(0), throwsStateError);
  });

  test(
      'snapshots keep source and resolved values independent of mutable inputs',
      () async {
    final sources = ['甲'];
    final values = ['jiǎ'];
    String? requested;
    final session = PassageReadingSession(sources, (text) async {
      requested = text;
      return values;
    });
    sources[0] = '乙';
    final reading = await session.reading(0);
    values[0] = 'changed';
    expect(requested, '甲');
    expect(reading, ['jiǎ']);
    expect(() => reading.add('mutable'), throwsUnsupportedError);
    session.dispose();
  });

  test(
      'scrolling a ten-thousand-paragraph edition retains a bounded working set',
      () async {
    final session = PassageReadingSession(
        List.generate(10000, (i) => '$i'), (text) async => [text]);
    for (var index = 0; index < 10000; index += 37) {
      session.prepareAt(index);
      expect(await session.reading(index), ['$index']);
      expect(session.retainedCount, lessThanOrEqualTo(48));
      expect(session.activeCount, lessThanOrEqualTo(4));
    }
    session.dispose();
    await flush();
  });
}
